import React, {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import {
  ActivityIndicator,
  Alert,
  Animated,
  AppState,
  BackHandler,
  Easing,
  Image,
  KeyboardAvoidingView,
  Platform,
  Pressable,
  RefreshControl,
  ScrollView,
  StatusBar,
  StyleSheet,
  Text,
  TextInput,
  View,
} from "react-native";
import { SafeAreaProvider, SafeAreaView } from "react-native-safe-area-context";
import { LinearGradient } from "expo-linear-gradient";
import * as ImagePicker from "expo-image-picker";
import * as ImageManipulator from "expo-image-manipulator";
import * as Crypto from "expo-crypto";
import { ApiClient, ApiError, type Schemas } from "@agrovision/api-client";
import {
  authMode,
  clearSession,
  restoreAccountToken,
  restoreOidc,
  saveAccountToken,
  signInOidc,
} from "./auth";
import { pollAssessment, runSubmission, type Draft } from "./flow";
import { cropName, defaultCrop, type Knowledge } from "./knowledge";
import {
  Button,
  Card,
  Chip,
  Heading,
  Icon,
  Label,
  Meta,
  Notice,
  SectionHeader,
  Stat,
  Tag,
} from "./components";
import { HistoryCard } from "./HistoryCard";
import { ResultView } from "./ResultView";
import { ModelView } from "./ModelView";
import { C, fonts, shadows } from "./theme";

type Screen =
  | "home"
  | "scan"
  | "preview"
  | "progress"
  | "result"
  | "history"
  | "login"
  | "model";
type Crop = Schemas["CatalogRead"]["crops"][number];

function cropSupport(crop: Crop) {
  if (crop.id === "auto") return "Модель определит культуру по фотографии";
  if (!crop.can_assess) return "Можно сохранить фото без анализа";
  if (crop.support_status === "development")
    return crop.model_version?.startsWith("dev-synthetic")
      ? "Демонстрационная обработка"
      : "Анализ листа";
  return "Проверка листьев";
}

function initials(value?: string | null) {
  const text = value?.trim();
  return text ? text.slice(0, 1).toUpperCase() : "A";
}

function AppContent() {
  const [screen, setScreen] = useState<Screen>("home");
  const [token, setToken] = useState<string | null>(null);
  const tokenRef = useRef(token);
  tokenRef.current = token;
  const api = useMemo(
    () =>
      new ApiClient(
        process.env.EXPO_PUBLIC_API_URL ?? "http://10.0.2.2:8000",
        () => tokenRef.current,
      ),
    [],
  );
  const [catalog, setCatalog] = useState<Schemas["CatalogRead"] | null>(null);
  const [knowledge, setKnowledge] = useState<Knowledge | null>(null);
  const [actor, setActor] = useState<Schemas["MeRead"] | null>(null);
  const [crop, setCrop] = useState<Crop | null>(null);
  const [history, setHistory] = useState<Schemas["ObservationRead"][]>([]);
  const [cursor, setCursor] = useState<string | null>(null);
  const [draft, setDraft] = useState<Draft | null>(null);
  const [assessment, setAssessment] = useState<
    Schemas["AssessmentRead"] | null
  >(null);
  const [observation, setObservation] = useState<
    Schemas["ObservationRead"] | null
  >(null);
  const [image, setImage] = useState<{
    uri: string;
    headers?: Record<string, string>;
  } | null>(null);
  const [busy, setBusy] = useState(false);
  const [stage, setStage] = useState("");
  const [error, setError] = useState("");
  const [operatorToken, setOperatorToken] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [registering, setRegistering] = useState(false);
  const [feedback, setFeedback] = useState("");
  const [feedbackSent, setFeedbackSent] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const active = useRef<AbortController | null>(null);
  const sessionEpoch = useRef(0);
  const submitLock = useRef(false);
  const newAttempt = useRef<{ source: string; key: string } | null>(null);
  const entrance = useRef(new Animated.Value(1)).current;

  const stop = useCallback(() => {
    active.current?.abort();
    active.current = null;
  }, []);

  const navigate = useCallback(
    (next: Screen) => {
      stop();
      setError("");
      setScreen(next);
    },
    [stop],
  );

  useEffect(() => {
    entrance.setValue(0);
    Animated.timing(entrance, {
      toValue: 1,
      duration: 220,
      easing: Easing.out(Easing.cubic),
      useNativeDriver: true,
    }).start();
  }, [entrance, screen]);

  const handleError = useCallback(
    (e: unknown) => {
      if ((e as Error)?.name === "AbortError") return;
      const a = e as ApiError;
      if (a.status === 401) {
        if (!tokenRef.current) {
          setError(a.message || "Неверный email или пароль.");
          return;
        }
        sessionEpoch.current++;
        newAttempt.current = null;
        stop();
        setToken(null);
        setActor(null);
        setHistory([]);
        setCursor(null);
        setFeedback("");
        setFeedbackSent(false);
        setOperatorToken("");
        setDraft(null);
        setObservation(null);
        setImage(null);
        setAssessment(null);
        setScreen("login");
        setError("Сессия завершилась. Войдите снова.");
        return;
      }
      setError(
        a instanceof ApiError
          ? `${a.message}${a.requestId ? ` · код обращения ${a.requestId}` : ""}${
              a.status === 429
                ? ` · повторите через ${a.retryAfter ?? "несколько"} секунд`
                : ""
            }`
          : ((e as Error)?.message ??
              "Не удалось подключиться. Проверьте сеть и адрес API."),
      );
    },
    [stop],
  );

  const loadCatalog = useCallback(async () => {
    try {
      setCatalog(await api.catalog());
    } catch (e) {
      handleError(e);
    }
  }, [api, handleError]);

  const loadKnowledge = useCallback(async () => {
    try {
      setKnowledge(await api.knowledge());
    } catch {
      // Catalog and stable condition ids still work without optional copy.
    }
  }, [api]);

  const loadHistory = useCallback(
    async (append = false) => {
      if (!tokenRef.current) return;
      const epoch = sessionEpoch.current;
      try {
        const p = await api.history(append ? (cursor ?? undefined) : undefined);
        if (epoch !== sessionEpoch.current) return;
        setHistory((old) =>
          append
            ? [...old, ...p.items.filter((n) => !old.some((o) => o.id === n.id))]
            : p.items,
        );
        setCursor(p.next_cursor);
      } catch (e) {
        if (epoch === sessionEpoch.current) handleError(e);
      }
    },
    [api, cursor, handleError],
  );

  useEffect(() => {
    void loadCatalog();
    void loadKnowledge();
    const epoch = sessionEpoch.current;
    if (authMode === "password")
      void restoreAccountToken()
        .then((t) => {
          if (t && epoch === sessionEpoch.current) setToken(t);
        })
        .catch(handleError);
    if (authMode === "oidc")
      void restoreOidc()
        .then((t) => {
          if (t && epoch === sessionEpoch.current) setToken(t);
        })
        .catch(handleError);
    return stop;
  }, []);

  useEffect(() => {
    if (!token) return;
    const epoch = sessionEpoch.current;
    void api
      .me()
      .then((a) => {
        if (epoch === sessionEpoch.current) {
          setActor(a);
          void loadHistory();
        }
      })
      .catch(handleError);
  }, [token]);

  useEffect(() => {
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      if (screen === "home") return false;
      navigate(screen === "preview" ? "scan" : "home");
      return true;
    });
    return () => sub.remove();
  }, [screen, navigate]);

  useEffect(() => {
    const sub = AppState.addEventListener("change", (state) => {
      if (state !== "active") stop();
    });
    return () => sub.remove();
  }, [stop]);

  const login = async () => {
    const epoch = sessionEpoch.current;
    setBusy(true);
    setError("");
    try {
      let t: string | null;
      if (authMode === "password") {
        const creds = { email: email.trim(), password };
        const res = registering
          ? await api.register({
              ...creds,
              display_name: displayName.trim() || null,
            })
          : await api.login(creds);
        t = res.access_token;
      } else if (authMode === "development") {
        t = operatorToken.trim().replace(/^Bearer\s+/i, "");
      } else {
        t = await signInOidc();
      }
      if (!t || epoch !== sessionEpoch.current) return;
      tokenRef.current = t;
      await api.me();
      if (epoch !== sessionEpoch.current) return;
      if (authMode === "password") await saveAccountToken(t);
      sessionEpoch.current++;
      setToken(t);
      setOperatorToken("");
      setPassword("");
      setRegistering(false);
      navigate("home");
    } catch (e) {
      tokenRef.current = null;
      handleError(e);
    } finally {
      setBusy(false);
    }
  };

  const logout = async () => {
    sessionEpoch.current++;
    newAttempt.current = null;
    stop();
    tokenRef.current = null;
    setToken(null);
    setActor(null);
    setHistory([]);
    setCursor(null);
    setDraft(null);
    setObservation(null);
    setAssessment(null);
    setImage(null);
    setFeedback("");
    setFeedbackSent(false);
    setOperatorToken("");
    setPassword("");
    navigate("home");
    await clearSession();
  };

  const start = () => {
    if (!token) {
      navigate("login");
      return;
    }
    setDraft(null);
    newAttempt.current = null;
    setImage(null);
    setAssessment(null);
    setObservation(null);
    setFeedback("");
    setFeedbackSent(false);
    setCrop(defaultCrop(catalog?.crops ?? []));
    navigate("scan");
  };

  const pick = async (camera: boolean) => {
    if (!crop) return;
    const epoch = sessionEpoch.current;
    setError("");
    setBusy(true);
    try {
      if (camera) {
        const p = await ImagePicker.requestCameraPermissionsAsync();
        if (!p.granted) {
          setError(
            "Разрешите камеру в настройках Android или выберите снимок из галереи.",
          );
          return;
        }
      }
      const response = await (camera
        ? ImagePicker.launchCameraAsync({
            mediaTypes: ["images"],
            quality: 0.95,
            exif: false,
          })
        : ImagePicker.launchImageLibraryAsync({
            mediaTypes: ["images"],
            quality: 0.95,
            exif: false,
          }));
      if (response.canceled || epoch !== sessionEpoch.current) return;
      const asset = response.assets[0];
      const resize =
        asset.width > 2048 || asset.height > 2048
          ? [
              {
                resize:
                  asset.width >= asset.height
                    ? { width: 2048 }
                    : { height: 2048 },
              },
            ]
          : [];
      const processed = await ImageManipulator.manipulateAsync(
        asset.uri,
        resize,
        { compress: 0.9, format: ImageManipulator.SaveFormat.JPEG },
      );
      if (epoch !== sessionEpoch.current) return;
      const d: Draft = {
        observationId: Crypto.randomUUID(),
        photoId: Crypto.randomUUID(),
        key: Crypto.randomUUID(),
        cropId: crop.id,
        capturedAt: new Date().toISOString(),
        notes: "",
        uri: processed.uri,
      };
      setDraft(d);
      setImage({ uri: d.uri });
      navigate("preview");
    } catch (e) {
      handleError(e);
    } finally {
      setBusy(false);
    }
  };

  const watch = async (id: string, controller: AbortController) => {
    const epoch = sessionEpoch.current;
    const a = await pollAssessment(api, id, controller.signal, (snapshot) => {
      if (epoch === sessionEpoch.current) setAssessment(snapshot);
    });
    if (epoch !== sessionEpoch.current) return;
    setAssessment(a);
    setScreen("result");
    void loadHistory();
  };

  const submit = async () => {
    if (!draft || !crop || submitLock.current) return;
    const epoch = sessionEpoch.current;
    submitLock.current = true;
    stop();
    const controller = new AbortController();
    active.current = controller;
    setBusy(true);
    setError("");
    setScreen("progress");
    try {
      const r = await runSubmission(
        api,
        draft,
        crop.can_assess,
        controller.signal,
        setStage,
      );
      if (epoch !== sessionEpoch.current) return;
      if (r.assessment) {
        setAssessment(r.assessment);
        await watch(r.assessment.id, controller);
      } else {
        const saved = await api.observation(
          r.observationId,
          controller.signal,
        );
        if (epoch !== sessionEpoch.current) return;
        setObservation(saved);
        setAssessment(null);
        setScreen("result");
        void loadHistory();
      }
    } catch (e) {
      handleError(e);
    } finally {
      submitLock.current = false;
      setBusy(false);
    }
  };

  const resume = async () => {
    if (!assessment) return;
    stop();
    const c = new AbortController();
    active.current = c;
    setBusy(true);
    setError("");
    try {
      await watch(assessment.id, c);
    } catch (e) {
      handleError(e);
    } finally {
      setBusy(false);
    }
  };

  const retryFailed = async () => {
    if (!assessment || submitLock.current) return;
    const epoch = sessionEpoch.current;
    submitLock.current = true;
    const old = assessment;
    if (newAttempt.current?.source !== old.id)
      newAttempt.current = { source: old.id, key: Crypto.randomUUID() };
    stop();
    const c = new AbortController();
    active.current = c;
    setBusy(true);
    setError("");
    setStage("Создаём новую попытку");
    setScreen("progress");
    try {
      const next = await api.createAssessment(
        {
          observation_id: old.observation_id,
          primary_photo_id: old.primary_photo_id,
        },
        newAttempt.current!.key,
        c.signal,
      );
      if (epoch !== sessionEpoch.current) return;
      newAttempt.current = null;
      setAssessment(next);
      await watch(next.id, c);
    } catch (e) {
      handleError(e);
    } finally {
      submitLock.current = false;
      setBusy(false);
    }
  };

  const openObservation = async (o: Schemas["ObservationRead"]) => {
    const epoch = sessionEpoch.current;
    newAttempt.current = null;
    navigate("result");
    const c = new AbortController();
    active.current = c;
    setBusy(true);
    setError("");
    setDraft(null);
    setImage(null);
    setObservation(o);
    setAssessment(o.assessments.at(-1) ?? null);
    setFeedbackSent(false);
    setFeedback("");
    try {
      const p = o.photos.find((photo) => photo.status === "ready");
      if (p) {
        const u = await api.contentUrl(p.id, c.signal);
        if (epoch === sessionEpoch.current && !c.signal.aborted)
          setImage(api.privateImage(u.url));
      }
    } catch (e) {
      handleError(e);
    } finally {
      setBusy(false);
    }
  };

  const sendFeedback = (helpful: boolean | null, suspected: boolean) => {
    if (!assessment) return;
    const epoch = sessionEpoch.current;
    setBusy(true);
    void api
      .feedback(assessment.id, {
        helpful,
        suspected_error: suspected,
        note: feedback || null,
      })
      .then(() => {
        if (epoch === sessionEpoch.current) setFeedbackSent(true);
      })
      .catch(handleError)
      .finally(() => setBusy(false));
  };

  const removeObservation = () => {
    const id = observation?.id ?? assessment?.observation_id;
    if (!id) return;
    const epoch = sessionEpoch.current;
    setBusy(true);
    void api
      .deleteObservation(id)
      .then(() => {
        if (epoch !== sessionEpoch.current) return;
        setImage(null);
        setObservation(null);
        setAssessment(null);
        navigate("history");
        void loadHistory();
      })
      .catch(handleError)
      .finally(() => setBusy(false));
  };

  const researchModel =
    catalog?.crops.some(
      (item) => item.model_version && !item.model_version.startsWith("dev-synthetic"),
    ) ?? false;
  const primary =
    screen === "home" || screen === "history" || screen === "scan";
  const cropCount =
    catalog?.crops.filter((item) => item.id !== "auto").length ?? 8;
  const classesCount = catalog?.crops.find((item) => item.id === "auto")?.classes
    .length;

  return (
    <SafeAreaView style={s.safe} edges={["top", "bottom"]}>
      <StatusBar barStyle="dark-content" backgroundColor={C.background} />
      <KeyboardAvoidingView
        style={{ flex: 1 }}
        behavior={Platform.OS === "ios" ? "padding" : undefined}
      >
        <View style={s.header}>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="На главную"
            onPress={() => navigate("home")}
            style={s.brandButton}
          >
            <LinearGradient
              colors={["#2C8F55", C.brand]}
              start={{ x: 0, y: 0 }}
              end={{ x: 1, y: 1 }}
              style={s.logo}
            >
              <Icon name="leaf" size={21} color={C.surface} />
            </LinearGradient>
            <View>
              <Text style={s.brand}>AgroVision</Text>
              <Text style={s.brandCaption}>
                {primary ? "полевой помощник" : "назад к наблюдениям"}
              </Text>
            </View>
          </Pressable>
          <View style={s.headerActions}>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="О модели"
              onPress={() => navigate("model")}
              style={s.iconButton}
            >
              <Icon name="chart-box-outline" size={21} color={C.text} />
            </Pressable>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={token ? "Аккаунт" : "Войти"}
              onPress={() =>
                token
                  ? Alert.alert(
                      "Аккаунт",
                      actor?.display_name ?? "Вы вошли в AgroVision",
                      [
                        { text: "Закрыть" },
                        { text: "Выйти", onPress: () => void logout() },
                      ],
                    )
                  : navigate("login")
              }
              style={[s.avatar, !token && { backgroundColor: C.surfaceAlt }]}
            >
              {token ? (
                <Text style={s.avatarText}>
                  {initials(actor?.display_name ?? "A")}
                </Text>
              ) : (
                <Icon name="account-outline" size={19} color={C.brandDark} />
              )}
            </Pressable>
          </View>
        </View>

        <ScrollView
          contentContainerStyle={s.content}
          keyboardShouldPersistTaps="handled"
          refreshControl={
            primary ? (
              <RefreshControl
                refreshing={refreshing}
                onRefresh={() => {
                  setRefreshing(true);
                  Promise.all([
                    loadCatalog(),
                    loadKnowledge(),
                    loadHistory(),
                  ]).finally(() => setRefreshing(false));
                }}
                tintColor={C.brand}
              />
            ) : undefined
          }
        >
          {catalog?.runtime_mode === "development" && !researchModel && (
            <Notice
              tone="warn"
              title="Демонстрационный режим"
              body="Обработчик проверяет работу приложения. Диагноз и оценка вероятности не выполняются."
            />
          )}
          {error !== "" && (
            <Notice tone="bad" body={error}>
              <Button
                variant="ghost"
                label="Закрыть"
                onPress={() => setError("")}
                style={s.inlineButton}
              />
            </Notice>
          )}

          <Animated.View
            style={{
              opacity: entrance,
              transform: [
                {
                  translateY: entrance.interpolate({
                    inputRange: [0, 1],
                    outputRange: [8, 0],
                  }),
                },
              ],
              gap: 14,
            }}
          >
            {screen === "home" && (
              <>
                <LinearGradient
                  colors={["#1B6B3A", "#2F8C55"]}
                  start={{ x: 0, y: 0 }}
                  end={{ x: 1, y: 1 }}
                  style={s.hero}
                >
                  <View style={s.heroOrbOne} />
                  <View style={s.heroOrbTwo} />
                  <View style={s.heroPill}>
                    <Icon name="leaf" size={14} color={C.surface} />
                    <Text style={s.heroPillText}>
                      {cropCount} культур · Авто
                    </Text>
                  </View>
                  <Text style={s.heroTitle}>Проверьте лист{"\n"}за минуту</Text>
                  <Text style={s.heroBody}>
                    Снимите один лист крупным планом — покажем вероятные
                    признаки и что делать дальше.
                  </Text>
                  <Pressable
                    onPress={start}
                    style={({ pressed }) => [
                      s.heroButton,
                      pressed && { opacity: 0.86 },
                    ]}
                  >
                    <Icon name="camera-plus-outline" size={20} color={C.brandDark} />
                    <Text style={s.heroButtonText}>Сканировать лист</Text>
                  </Pressable>
                </LinearGradient>

                <View style={s.statsRow}>
                  <Stat
                    value={String(cropCount)}
                    label="культур"
                    icon="sprout"
                  />
                  <Stat
                    value={classesCount ? String(classesCount) : "47"}
                    label="классов"
                    icon="shape-outline"
                  />
                  <Stat value="1" label="лист" icon="leaf" />
                </View>

                <SectionHeader
                  title="Последние наблюдения"
                  action={history.length ? "Все" : undefined}
                  onAction={() => {
                    navigate("history");
                    void loadHistory();
                  }}
                />
                {history.length ? (
                  <View style={{ gap: 9 }}>
                    {history.slice(0, 3).map((item) => (
                      <HistoryCard
                        key={item.id}
                        api={api}
                        knowledge={knowledge}
                        observation={item}
                        compact
                        onPress={() => void openObservation(item)}
                      />
                    ))}
                  </View>
                ) : (
                  <Card style={s.emptyCard}>
                    <View style={s.emptyIcon}>
                      <Icon name="leaf" size={26} color={C.brand} />
                    </View>
                    <View style={{ flex: 1, gap: 3 }}>
                      <Text style={s.cardTitle}>
                        {token ? "Пока нет наблюдений" : "История под защитой"}
                      </Text>
                      <Text style={s.muted}>
                        {token
                          ? "Первое фото появится здесь после сохранения."
                          : "Войдите, чтобы сохранять снимки и возвращаться к результатам."}
                      </Text>
                    </View>
                    {!token && (
                      <Button
                        variant="ghost"
                        label="Войти"
                        onPress={() => navigate("login")}
                        style={s.inlineButton}
                      />
                    )}
                  </Card>
                )}

                <SectionHeader title="Как это работает" />
                <Card style={{ gap: 16 }}>
                  {[
                    {
                      icon: "sprout" as const,
                      title: "Выберите культуру",
                      body: "Или оставьте «Авто» — модель определит её по фото.",
                    },
                    {
                      icon: "camera-outline" as const,
                      title: "Снимите один лист",
                      body: "Крупно, в фокусе, при мягком дневном свете.",
                    },
                    {
                      icon: "chart-line" as const,
                      title: "Получите разбор",
                      body: "Вероятные признаки, качество снимка и рекомендации.",
                    },
                  ].map((step, index) => (
                    <View key={step.title} style={s.step}>
                      <View style={s.stepNumber}>
                        <Text style={s.stepNumberText}>{index + 1}</Text>
                      </View>
                      <View style={{ flex: 1, gap: 2 }}>
                        <Text style={s.cardTitle}>{step.title}</Text>
                        <Text style={s.muted}>{step.body}</Text>
                      </View>
                      <Icon name={step.icon} size={22} color={C.brand} />
                    </View>
                  ))}
                </Card>

                <Card style={s.modelCard}>
                  <View style={s.modelIcon}>
                    <Icon name="chart-box-outline" size={24} color={C.brand} />
                  </View>
                  <View style={{ flex: 1, gap: 3 }}>
                    <Text style={s.cardTitle}>AgroVision KZ</Text>
                    <Text style={s.muted}>
                      Метрики, культуры и ограничения модели.
                    </Text>
                  </View>
                  <Button
                    variant="ghost"
                    label="Открыть"
                    onPress={() => navigate("model")}
                    style={s.inlineButton}
                  />
                </Card>
                <Meta>
                  Результат носит ориентировочный характер и не заменяет осмотр
                  агронома или лабораторный анализ.
                </Meta>
              </>
            )}

            {screen === "scan" && (
              <>
                <Heading
                  eyebrow="Новый анализ"
                  title="Что фотографируем?"
                  body="Выберите культуру или оставьте «Авто» — так проще, если не уверены."
                />
                <View style={s.chips}>
                  {catalog?.crops.map((item) => (
                    <Chip
                      key={item.id}
                      label={item.name_ru}
                      selected={crop?.id === item.id}
                      disabled={item.id === "auto" && !item.can_assess}
                      icon={
                        item.id === "auto"
                          ? "auto-fix"
                          : item.id === "wheat"
                            ? "grain"
                            : item.id === "apple"
                              ? "apple"
                              : item.id === "grape"
                                ? "fruit-grapes"
                                : "sprout"
                      }
                      onPress={() => setCrop(item)}
                    />
                  ))}
                </View>
                {crop && (
                  <Card style={s.selectedCard}>
                    <View style={s.selectedIcon}>
                      <Icon
                        name={crop.id === "auto" ? "auto-fix" : "sprout"}
                        size={22}
                        color={C.brand}
                      />
                    </View>
                    <View style={{ flex: 1, gap: 2 }}>
                      <Text style={s.cardTitle}>{crop.name_ru}</Text>
                      <Text style={s.muted}>{cropSupport(crop)}</Text>
                    </View>
                    {crop.id === "auto" && <Tag>рекомендуется</Tag>}
                  </Card>
                )}
                {!catalog && (
                  <Button
                    variant="secondary"
                    label="Загрузить каталог"
                    onPress={() => void loadCatalog()}
                  />
                )}
                <Card style={s.captureCard}>
                  <View style={s.captureIcon}>
                    <Icon name="camera-outline" size={30} color={C.brand} />
                  </View>
                  <Text style={s.captureTitle}>Один лист крупным планом</Text>
                  <Text style={[s.muted, { textAlign: "center" }]}>
                    Резкость · равномерный свет · весь лист в кадре
                  </Text>
                  <Button
                    disabled={!crop || busy}
                    loading={busy}
                    label={busy ? "Подготавливаем фото…" : "Открыть камеру"}
                    icon="camera"
                    onPress={() => void pick(true)}
                    style={{ width: "100%" }}
                  />
                  <Button
                    variant="secondary"
                    disabled={!crop || busy}
                    label="Выбрать из галереи"
                    icon="image-multiple-outline"
                    onPress={() => void pick(false)}
                    style={{ width: "100%" }}
                  />
                </Card>
                {!crop?.can_assess && crop && (
                  <Notice
                    tone="warn"
                    title="Анализ пока недоступен"
                    body="Фото и заметку можно сохранить в истории без вывода модели."
                  />
                )}
                <View style={s.tipsRow}>
                  <Tag>без фильтров</Tag>
                  <Tag>один лист</Tag>
                  <Tag>дневной свет</Tag>
                </View>
                <Meta>
                  Из галереи передаётся только выбранный снимок. Камера
                  запрашивает разрешение при съёмке.
                </Meta>
              </>
            )}

            {screen === "preview" && draft && (
              <>
                <Heading
                  eyebrow="Шаг 2"
                  title="Проверьте снимок"
                  body="Хороший кадр важнее количества фотографий."
                />
                <View style={s.previewWrap}>
                  <Image
                    source={{ uri: draft.uri }}
                    style={s.previewImage}
                    accessibilityLabel="Основной снимок листа"
                  />
                  <View style={s.previewBadge}>
                    <Icon name="leaf" size={14} color={C.surface} />
                    <Text style={s.previewBadgeText}>
                      {cropName(knowledge, crop?.id ?? "auto", crop?.name_ru)}
                    </Text>
                  </View>
                </View>
                <Card style={{ gap: 10 }}>
                  <Label>Заметка</Label>
                  <TextInput
                    accessibilityLabel="Заметка к наблюдению"
                    style={[s.input, { minHeight: 92, textAlignVertical: "top" }]}
                    multiline
                    maxLength={1000}
                    value={draft.notes}
                    onChangeText={(notes) => setDraft({ ...draft, notes })}
                    placeholder="Что вы заметили? Необязательно"
                    placeholderTextColor={C.muted}
                  />
                  <Meta>{draft.notes.length}/1000 · без привязки к участку</Meta>
                </Card>
                <Button
                  label={
                    crop?.can_assess
                      ? "Отправить на анализ"
                      : "Сохранить без анализа"
                  }
                  icon="send-outline"
                  onPress={() => void submit()}
                />
                <Button
                  variant="secondary"
                  label="Переснять фото"
                  icon="camera-retake-outline"
                  onPress={() => navigate("scan")}
                />
                <Notice
                  tone="info"
                  title="Что дальше"
                  body="Снимок загрузится в вашу историю. Анализ продолжится на сервере, даже если закрыть экран."
                />
              </>
            )}

            {screen === "progress" && (
              <>
                <Heading
                  eyebrow="Обработка"
                  title={
                    assessment?.status === "running"
                      ? "Рассматриваем снимок"
                      : "Сохраняем наблюдение"
                  }
                  body="Можно вернуться к истории. Принятая сервером оценка продолжится."
                />
                {image && <Image source={image} style={s.progressImage} />}
                <Card style={{ alignItems: "center", gap: 12 }}>
                  {busy ? (
                    <ActivityIndicator size="large" color={C.brand} />
                  ) : (
                    <View style={s.progressIcon}>
                      <Icon name="check-circle-outline" size={30} color={C.brand} />
                    </View>
                  )}
                  <Text accessibilityLiveRegion="polite" style={s.progressText}>
                    {assessment
                      ? {
                          queued: "Оценка принята в очередь",
                          running: "Выполняется обработка",
                          completed: "Готово",
                          failed: "Обработка завершилась с ошибкой",
                        }[assessment.status]
                      : stage}
                  </Text>
                  <Text style={[s.muted, { textAlign: "center" }]}>
                    Первый запуск модели может занять до минуты: сервер
                    загружает ансамбль.
                  </Text>
                </Card>
                {!busy && (
                  <Button
                    label="Продолжить"
                    icon="arrow-right"
                    onPress={() =>
                      void (newAttempt.current
                        ? retryFailed()
                        : assessment
                          ? resume()
                          : submit())
                    }
                  />
                )}
                <Button
                  variant="secondary"
                  label="Открыть историю"
                  icon="history"
                  onPress={() => {
                    navigate("history");
                    void loadHistory();
                  }}
                />
                <Meta>
                  Уход с экрана прекращает ожидание на устройстве. Сохранённые
                  записи остаются на сервере.
                </Meta>
              </>
            )}

            {screen === "result" && (
              <ResultView
                assessment={assessment}
                image={image}
                knowledge={knowledge}
                busy={busy}
                feedback={feedback}
                feedbackSent={feedbackSent}
                onFeedbackChange={setFeedback}
                onFeedback={sendFeedback}
                onNew={start}
                onHistory={() => {
                  navigate("history");
                  void loadHistory();
                }}
                onDelete={() =>
                  Alert.alert(
                    "Удалить наблюдение?",
                    "Фото и результаты станут недоступны.",
                    [
                      { text: "Отмена" },
                      {
                        text: "Удалить",
                        style: "destructive",
                        onPress: removeObservation,
                      },
                    ],
                  )
                }
                showDelete={Boolean(observation || assessment)}
                onRetry={() => void retryFailed()}
                onResume={() => void resume()}
              />
            )}

            {screen === "history" && (
              <>
                <Heading
                  eyebrow="Архив"
                  title="История наблюдений"
                  body="Снимки и результаты, к которым можно вернуться."
                />
                {!token ? (
                  <Card style={s.emptyCard}>
                    <View style={s.emptyIcon}>
                      <Icon name="history" size={26} color={C.brand} />
                    </View>
                    <View style={{ flex: 1, gap: 3 }}>
                      <Text style={s.cardTitle}>Войдите в аккаунт</Text>
                      <Text style={s.muted}>
                        История хранится приватно и доступна только вам.
                      </Text>
                    </View>
                    <Button
                      variant="ghost"
                      label="Войти"
                      onPress={() => navigate("login")}
                      style={s.inlineButton}
                    />
                  </Card>
                ) : history.length ? (
                  <View style={{ gap: 9 }}>
                    {history.map((item) => (
                      <HistoryCard
                        key={item.id}
                        api={api}
                        knowledge={knowledge}
                        observation={item}
                        onPress={() => void openObservation(item)}
                      />
                    ))}
                  </View>
                ) : (
                  <Card style={s.emptyCard}>
                    <View style={s.emptyIcon}>
                      <Icon name="leaf" size={26} color={C.brand} />
                    </View>
                    <View style={{ flex: 1, gap: 3 }}>
                      <Text style={s.cardTitle}>Пока нет наблюдений</Text>
                      <Text style={s.muted}>
                        Создайте первое — оно появится здесь после сохранения.
                      </Text>
                    </View>
                  </Card>
                )}
                {cursor && (
                  <Button
                    variant="secondary"
                    label="Показать ещё"
                    onPress={() => void loadHistory(true)}
                  />
                )}
                <Button
                  label="Новое наблюдение"
                  icon="camera-plus-outline"
                  onPress={start}
                />
              </>
            )}

            {screen === "login" && (
              <>
                <View style={s.loginHero}>
                  <LinearGradient
                    colors={["#2C8F55", C.brand]}
                    style={s.loginLogo}
                  >
                    <Icon name="leaf" size={30} color={C.surface} />
                  </LinearGradient>
                  <Text style={s.loginTitle}>Ваши наблюдения под защитой</Text>
                  <Text style={[s.muted, { textAlign: "center" }]}>
                    Войдите, чтобы сохранять снимки и видеть только свою
                    историю.
                  </Text>
                </View>
                <Card style={{ gap: 12 }}>
                  {authMode === "password" ? (
                    <>
                      {registering && (
                        <TextInput
                          accessibilityLabel="Имя"
                          style={s.input}
                          value={displayName}
                          onChangeText={setDisplayName}
                          placeholder="Имя (необязательно)"
                          placeholderTextColor={C.muted}
                          maxLength={80}
                        />
                      )}
                      <TextInput
                        accessibilityLabel="Email"
                        style={s.input}
                        autoCapitalize="none"
                        autoCorrect={false}
                        keyboardType="email-address"
                        textContentType="emailAddress"
                        value={email}
                        onChangeText={setEmail}
                        placeholder="Email"
                        placeholderTextColor={C.muted}
                      />
                      <TextInput
                        accessibilityLabel="Пароль"
                        style={s.input}
                        secureTextEntry
                        autoCapitalize="none"
                        autoCorrect={false}
                        textContentType={registering ? "newPassword" : "password"}
                        value={password}
                        onChangeText={setPassword}
                        placeholder={
                          registering
                            ? "Пароль (минимум 8 символов)"
                            : "Пароль"
                        }
                        placeholderTextColor={C.muted}
                        maxLength={128}
                      />
                    </>
                  ) : authMode === "development" ? (
                    <>
                      <Notice
                        tone="warn"
                        title="Вход для локальной разработки"
                        body="Введите подписанный токен оператора. Он хранится только в памяти."
                      />
                      <TextInput
                        accessibilityLabel="Токен оператора"
                        style={s.input}
                        secureTextEntry
                        autoCapitalize="none"
                        autoCorrect={false}
                        value={operatorToken}
                        onChangeText={setOperatorToken}
                        placeholder="Bearer token"
                        placeholderTextColor={C.muted}
                      />
                    </>
                  ) : (
                    <Notice
                      title="Безопасный вход"
                      body="Откроется страница провайдера. Пароль не передаётся AgroVision."
                    />
                  )}
                  <Button
                    disabled={
                      busy ||
                      (authMode === "development" && !operatorToken.trim()) ||
                      (authMode === "password" &&
                        (!email.trim() ||
                          (registering ? password.length < 8 : !password)))
                    }
                    loading={busy}
                    label={
                      authMode === "password" && registering
                        ? "Создать аккаунт"
                        : "Войти"
                    }
                    icon="login"
                    onPress={() => void login()}
                  />
                  {authMode === "password" && (
                    <Button
                      variant="ghost"
                      label={
                        registering
                          ? "У меня уже есть аккаунт"
                          : "Создать аккаунт"
                      }
                      onPress={() => {
                        setRegistering((value) => !value);
                        setError("");
                      }}
                    />
                  )}
                </Card>
                <Button
                  variant="ghost"
                  label="Вернуться на главную"
                  icon="arrow-left"
                  onPress={() => navigate("home")}
                />
              </>
            )}

            {screen === "model" && <ModelView api={api} />}
          </Animated.View>
        </ScrollView>

        {primary && (
          <View style={s.tabBar}>
            {[
              {
                key: "home" as const,
                label: "Главная",
                icon: "home-variant-outline" as const,
                activeIcon: "home-variant" as const,
              },
              {
                key: "scan" as const,
                label: "Сканировать",
                icon: "camera-plus-outline" as const,
                activeIcon: "camera-plus" as const,
              },
              {
                key: "history" as const,
                label: "История",
                icon: "history" as const,
                activeIcon: "history" as const,
              },
            ].map((tab) => {
              const selected =
                (tab.key === "scan" && screen === "scan") ||
                (tab.key === "home" && screen === "home") ||
                (tab.key === "history" && screen === "history");
              return (
                <Pressable
                  key={tab.key}
                  onPress={() => {
                    if (tab.key === "scan") start();
                    else {
                      navigate(tab.key);
                      if (tab.key === "history") void loadHistory();
                    }
                  }}
                  style={[s.tab, selected && s.tabActive]}
                >
                  <Icon
                    name={selected ? tab.activeIcon : tab.icon}
                    size={22}
                    color={selected ? C.brand : C.muted}
                  />
                  <Text
                    style={[s.tabText, selected && { color: C.brand }]}
                  >
                    {tab.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>
        )}
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

export default function App() {
  return (
    <SafeAreaProvider>
      <AppContent />
    </SafeAreaProvider>
  );
}

const s = StyleSheet.create({
  safe: { flex: 1, backgroundColor: C.background },
  header: {
    paddingHorizontal: 16,
    paddingVertical: 10,
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
  },
  brandButton: { flexDirection: "row", alignItems: "center", gap: 10 },
  logo: {
    width: 40,
    height: 40,
    borderRadius: 14,
    alignItems: "center",
    justifyContent: "center",
  },
  brand: {
    fontFamily: fonts.heading,
    fontSize: 19,
    fontWeight: "700",
    color: C.text,
    letterSpacing: -0.3,
  },
  brandCaption: { fontSize: 10, color: C.muted, letterSpacing: 0.4 },
  headerActions: { flexDirection: "row", alignItems: "center", gap: 8 },
  iconButton: {
    width: 40,
    height: 40,
    borderRadius: 14,
    backgroundColor: C.surface,
    alignItems: "center",
    justifyContent: "center",
    ...shadows.card,
  },
  avatar: {
    width: 40,
    height: 40,
    borderRadius: 14,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  avatarText: { fontSize: 15, fontWeight: "800", color: C.brandDark },
  content: {
    padding: 16,
    paddingTop: 4,
    paddingBottom: 24,
    width: "100%",
    maxWidth: 720,
    alignSelf: "center",
  },
  hero: {
    borderRadius: 26,
    padding: 22,
    gap: 12,
    overflow: "hidden",
  },
  heroOrbOne: {
    position: "absolute",
    width: 190,
    height: 190,
    borderRadius: 95,
    backgroundColor: "rgba(255,255,255,0.08)",
    right: -60,
    top: -70,
  },
  heroOrbTwo: {
    position: "absolute",
    width: 140,
    height: 140,
    borderRadius: 70,
    backgroundColor: "rgba(217,245,194,0.10)",
    right: 30,
    bottom: -80,
  },
  heroPill: {
    alignSelf: "flex-start",
    flexDirection: "row",
    alignItems: "center",
    gap: 6,
    backgroundColor: "rgba(255,255,255,0.16)",
    borderRadius: 999,
    paddingHorizontal: 10,
    paddingVertical: 5,
  },
  heroPillText: { color: C.surface, fontSize: 11, fontWeight: "700" },
  heroTitle: {
    fontFamily: fonts.heading,
    color: C.surface,
    fontSize: 32,
    lineHeight: 36,
    fontWeight: "700",
    letterSpacing: -0.8,
  },
  heroBody: {
    color: "rgba(255,255,255,0.86)",
    fontSize: 14,
    lineHeight: 20,
    maxWidth: 290,
  },
  heroButton: {
    marginTop: 6,
    alignSelf: "flex-start",
    flexDirection: "row",
    alignItems: "center",
    gap: 8,
    backgroundColor: C.surface,
    borderRadius: 16,
    paddingHorizontal: 16,
    paddingVertical: 13,
  },
  heroButtonText: { color: C.brandDark, fontSize: 15, fontWeight: "800" },
  statsRow: { flexDirection: "row", gap: 9 },
  chips: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  selectedCard: {
    flexDirection: "row",
    alignItems: "center",
    gap: 12,
    paddingVertical: 14,
  },
  selectedIcon: {
    width: 42,
    height: 42,
    borderRadius: 14,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  captureCard: { alignItems: "center", gap: 12, paddingVertical: 24 },
  captureIcon: {
    width: 64,
    height: 64,
    borderRadius: 22,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  captureTitle: { fontSize: 20, fontWeight: "800", color: C.text },
  tipsRow: { flexDirection: "row", flexWrap: "wrap", gap: 6 },
  emptyCard: { flexDirection: "row", alignItems: "center", gap: 12 },
  emptyIcon: {
    width: 48,
    height: 48,
    borderRadius: 16,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  cardTitle: { fontSize: 15, fontWeight: "800", color: C.text },
  muted: { fontSize: 13, lineHeight: 19, color: C.muted },
  step: { flexDirection: "row", alignItems: "center", gap: 12 },
  stepNumber: {
    width: 30,
    height: 30,
    borderRadius: 10,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  stepNumberText: { color: C.brandDark, fontSize: 13, fontWeight: "800" },
  modelCard: { flexDirection: "row", alignItems: "center", gap: 12 },
  modelIcon: {
    width: 48,
    height: 48,
    borderRadius: 16,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  inlineButton: { minHeight: 38, paddingHorizontal: 8 },
  previewWrap: { position: "relative" },
  previewImage: {
    width: "100%",
    height: 330,
    resizeMode: "cover",
    borderRadius: 24,
    backgroundColor: C.surfaceAlt,
  },
  previewBadge: {
    position: "absolute",
    left: 12,
    bottom: 12,
    flexDirection: "row",
    alignItems: "center",
    gap: 6,
    backgroundColor: "rgba(16,77,41,0.86)",
    borderRadius: 999,
    paddingHorizontal: 10,
    paddingVertical: 6,
  },
  previewBadgeText: { color: C.surface, fontSize: 12, fontWeight: "700" },
  input: {
    backgroundColor: C.surfaceAlt,
    borderRadius: 14,
    padding: 14,
    fontSize: 15,
    color: C.text,
    minHeight: 50,
  },
  progressImage: {
    width: "100%",
    height: 220,
    resizeMode: "contain",
    backgroundColor: C.surfaceAlt,
    borderRadius: 22,
  },
  progressIcon: {
    width: 64,
    height: 64,
    borderRadius: 22,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  progressText: {
    fontSize: 19,
    fontWeight: "800",
    color: C.text,
    textAlign: "center",
  },
  loginHero: { alignItems: "center", gap: 10, paddingVertical: 18 },
  loginLogo: {
    width: 68,
    height: 68,
    borderRadius: 24,
    alignItems: "center",
    justifyContent: "center",
    marginBottom: 4,
    ...shadows.floating,
  },
  loginTitle: {
    fontFamily: fonts.heading,
    fontSize: 25,
    lineHeight: 30,
    fontWeight: "700",
    color: C.text,
    textAlign: "center",
    letterSpacing: -0.4,
  },
  tabBar: {
    flexDirection: "row",
    gap: 6,
    marginHorizontal: 16,
    marginBottom: 6,
    padding: 6,
    backgroundColor: C.surface,
    borderRadius: 22,
    ...shadows.floating,
  },
  tab: {
    flex: 1,
    alignItems: "center",
    justifyContent: "center",
    gap: 3,
    paddingVertical: 9,
    borderRadius: 16,
  },
  tabActive: { backgroundColor: C.tint },
  tabText: { fontSize: 10, fontWeight: "700", color: C.muted },
});

