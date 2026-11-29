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
  AppState,
  BackHandler,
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
import { MD3LightTheme, PaperProvider, BottomNavigation } from "react-native-paper";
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
import { cropName, defaultCrop, historyLabel, type Knowledge } from "./knowledge";
import { Button, Card, Chip, Heading, Label, Meta, Notice } from "./components";
import { ResultView } from "./ResultView";
import { ModelView } from "./ModelView";
import { C, serif } from "./theme";

type Screen =
  | "home"
  | "crops"
  | "capture"
  | "preview"
  | "progress"
  | "result"
  | "history"
  | "login"
  | "model";
type Crop = Schemas["CatalogRead"]["crops"][number];

const theme = {
  ...MD3LightTheme,
  colors: {
    ...MD3LightTheme.colors,
    primary: C.brand,
    secondaryContainer: C.tint,
    surface: C.surface,
    onSurface: C.text,
    onSurfaceVariant: C.muted,
  },
};

function cropSupport(crop: Crop) {
  if (!crop.can_assess) return "Сохранение фото без анализа";
  if (crop.support_status === "development")
    return crop.model_version?.startsWith("dev-synthetic")
      ? "Демонстрационная обработка"
      : "Анализ листа";
  return "Проверка листьев";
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
      // The catalog and result ids still work without the optional copy.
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
      navigate(screen === "preview" ? "capture" : "home");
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
    navigate("crops");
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

  const rows = (items: Schemas["ObservationRead"][]) =>
    items.map((o) => {
      const last = o.assessments.at(-1);
      const status = last
        ? {
            queued: "В очереди",
            running: "Анализируется",
            completed: "Результат готов",
            failed: "Технический сбой",
          }[last.status]
        : "Сохранено без анализа";
      return (
        <Pressable
          key={o.id}
          onPress={() => void openObservation(o)}
          accessibilityRole="button"
          style={({ pressed }) => [s.row, pressed && { opacity: 0.75 }]}
        >
          <View style={s.rowTop}>
            <Text style={s.rowTitle}>{historyLabel(knowledge, o)}</Text>
            <Text style={s.rowDate}>
              {new Date(o.captured_at).toLocaleDateString("ru-RU")}
            </Text>
          </View>
          <Text style={s.rowStatus}>{status}</Text>
          {o.notes && (
            <Text numberOfLines={2} style={s.rowNote}>
              {o.notes}
            </Text>
          )}
        </Pressable>
      );
    });

  const researchModel =
    catalog?.crops.some(
      (c) => c.model_version && !c.model_version.startsWith("dev-synthetic"),
    ) ?? false;
  const primary =
    screen === "home" || screen === "history" || screen === "crops";

  return (
    <SafeAreaView style={s.safe} edges={["top", "bottom"]}>
      <StatusBar barStyle="dark-content" backgroundColor={C.background} />
      <KeyboardAvoidingView
        style={{ flex: 1 }}
        behavior={Platform.OS === "ios" ? "padding" : undefined}
      >
        <View style={s.top}>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="На главную"
            onPress={() => navigate("home")}
            style={s.brandButton}
          >
            <Text style={s.brand}>
              {primary ? "AgroVision" : "‹ AgroVision"}
            </Text>
          </Pressable>
          <View style={s.topActions}>
            <Pressable
              accessibilityRole="button"
              onPress={() => navigate("model")}
              style={s.topLink}
            >
              <Text style={s.topLinkText}>О модели</Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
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
              style={s.topLink}
            >
              <Text style={s.topLinkText}>
                {token ? "Аккаунт" : "Войти"}
              </Text>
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
                  Promise.all([loadCatalog(), loadKnowledge(), loadHistory()]).finally(
                    () => setRefreshing(false),
                  );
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
                variant="secondary"
                label="Закрыть сообщение"
                onPress={() => setError("")}
              />
            </Notice>
          )}

          {screen === "home" && (
            <>
              <View style={s.pill}>
                <Text style={s.pillText}>Полевой помощник</Text>
              </View>
              <Heading
                title="Забота о растениях начинается с фото"
                body="Сохраните наблюдение и проверьте видимые признаки на листе."
              />
              <View style={s.hero}>
                <Text style={s.heroTitle}>Что с моим растением?</Text>
                <Text style={s.heroBody}>
                  Снимите один лист крупным планом. Культуру можно выбрать
                  вручную или оставить «Авто».
                </Text>
              </View>
              <Button label="Новое наблюдение" onPress={start} />
              <View style={s.sectionRow}>
                <Text style={s.sectionTitle}>Последние наблюдения</Text>
                {history.length > 0 && (
                  <Pressable
                    onPress={() => {
                      navigate("history");
                      void loadHistory();
                    }}
                  >
                    <Text style={s.linkText}>Вся история</Text>
                  </Pressable>
                )}
              </View>
              {history.length ? (
                rows(history.slice(0, 3))
              ) : (
                <Notice
                  title={token ? "Пока нет наблюдений" : "Ваша история в одном месте"}
                  body={
                    token
                      ? "Первое фото появится здесь после сохранения."
                      : "Войдите, чтобы сохранять снимки и возвращаться к результатам."
                  }
                />
              )}
              <Card>
                <Label>Как это работает</Label>
                <Text style={s.body}>Один лист · мягкий дневной свет · без фильтров.</Text>
                <Text style={s.muted}>
                  Модель показывает гипотезы по видимым признакам. Для
                  подтверждения причины нужен специалист.
                </Text>
                <Button
                  variant="secondary"
                  label="О модели и метриках"
                  onPress={() => navigate("model")}
                />
              </Card>
              {!catalog && (
                <Button
                  variant="secondary"
                  label="Повторить подключение"
                  onPress={() => void loadCatalog()}
                />
              )}
            </>
          )}

          {screen === "login" && (
            <>
              <Heading
                eyebrow="Аккаунт"
                title="Ваши наблюдения — под защитой"
                body="Войдите, чтобы сохранять снимки и видеть только свою историю."
              />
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
                      registering ? "Пароль (минимум 8 символов)" : "Пароль"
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
                    body="Введите подписанный токен оператора. Он хранится только в памяти приложения и исчезнет после закрытия."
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
                  body="Откроется страница вашего провайдера. Пароль не передаётся AgroVision."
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
                label={
                  busy
                    ? "Подключаемся…"
                    : authMode === "password" && registering
                      ? "Создать аккаунт"
                      : "Войти"
                }
                onPress={() => void login()}
              />
              {authMode === "password" && (
                <Button
                  variant="secondary"
                  label={registering ? "У меня уже есть аккаунт" : "Создать аккаунт"}
                  onPress={() => {
                    setRegistering((v) => !v);
                    setError("");
                  }}
                />
              )}
              <Button
                variant="secondary"
                label="Вернуться на главную"
                onPress={() => navigate("home")}
              />
            </>
          )}

          {screen === "crops" && (
            <>
              <Heading
                eyebrow="Шаг 1"
                title="Какая это культура?"
                body="«Авто» определит культуру по фотографии. Можно указать вручную, если уверены."
              />
              <View style={s.chips}>
                {catalog?.crops.map((c) => (
                  <Chip
                    key={c.id}
                    label={c.name_ru}
                    selected={crop?.id === c.id}
                    disabled={c.id === "auto" && !c.can_assess}
                    onPress={() => setCrop(c)}
                  />
                ))}
              </View>
              {crop && (
                <Card>
                  <Label>{crop.name_ru}</Label>
                  <Text style={s.muted}>{cropSupport(crop)}</Text>
                  {!crop.can_assess && (
                    <Text style={s.muted}>
                      Для этой культуры доступно только сохранение фото без
                      анализа.
                    </Text>
                  )}
                </Card>
              )}
              {!catalog && (
                <Button
                  variant="secondary"
                  label="Загрузить каталог"
                  onPress={() => void loadCatalog()}
                />
              )}
              <Button
                label="Продолжить"
                disabled={!crop}
                onPress={() => navigate("capture")}
              />
              <Button
                variant="secondary"
                label="На главную"
                onPress={() => navigate("home")}
              />
            </>
          )}

          {screen === "capture" && (
            <>
              <Heading
                eyebrow="Шаг 2"
                title={`${crop?.name_ru ?? "Растение"} · лист`}
                body={
                  crop?.id === "auto"
                    ? "Снимите один лист крупным планом — культуру определит модель."
                    : "Найдите лист с заметными признаками. Снимайте при мягком дневном свете."
                }
              />
              {!crop?.can_assess && (
                <Notice
                  tone="warn"
                  title="Анализ пока недоступен"
                  body="Фото и заметку можно сохранить в истории без диагностического вывода."
                />
              )}
              <View style={s.capture}>
                <Text style={s.captureTitle}>
                  Один лист{"\n"}крупным планом
                </Text>
                <Text style={s.captureHint}>
                  Резкость · равномерный свет · весь лист в кадре
                </Text>
              </View>
              <Button
                disabled={busy}
                loading={busy}
                label={busy ? "Подготавливаем фото…" : "Открыть камеру"}
                onPress={() => void pick(true)}
              />
              <Button
                variant="secondary"
                disabled={busy}
                label="Выбрать из галереи"
                onPress={() => void pick(false)}
              />
              <Button
                variant="secondary"
                label="Изменить культуру"
                onPress={() => navigate("crops")}
              />
              <Meta>
                Разрешение камеры запрашивается только при съёмке. Из галереи
                передаётся только выбранный снимок.
              </Meta>
            </>
          )}

          {screen === "preview" && draft && (
            <>
              <Heading
                eyebrow="Шаг 3"
                title="Всё хорошо видно?"
                body="Проверьте резкость и освещение перед отправкой."
              />
              <Image
                source={{ uri: draft.uri }}
                style={s.photo}
                accessibilityLabel="Основной снимок листа"
              />
              <View style={s.rowInline}>
                <Text style={s.body}>{cropName(knowledge, crop?.id ?? "auto", crop?.name_ru)} · лист</Text>
                <Text style={s.muted}>Одно фото — один анализ</Text>
              </View>
              <TextInput
                accessibilityLabel="Заметка к наблюдению"
                style={[s.input, { minHeight: 100, textAlignVertical: "top" }]}
                multiline
                maxLength={1000}
                value={draft.notes}
                onChangeText={(notes) => setDraft({ ...draft, notes })}
                placeholder="Что вы заметили? Заметка необязательна"
                placeholderTextColor={C.muted}
              />
              <Meta>{draft.notes.length}/1000 · запись без привязки к участку</Meta>
              <Button
                label={
                  crop?.can_assess
                    ? "Отправить на анализ"
                    : "Сохранить без анализа"
                }
                onPress={() => void submit()}
              />
              <Button
                variant="secondary"
                label="Переснять фото"
                onPress={() => navigate("capture")}
              />
              <Meta>
                Снимок будет загружен на сервер и сохранён в вашей истории. Для
                отправки нужна сеть.
              </Meta>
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
              {image && <Image source={image} style={s.photo} />}
              <Card style={{ alignItems: "center" }}>
                {busy && <ActivityIndicator size="large" color={C.brand} />}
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
                <Text style={s.muted}>
                  Первый запуск KZ-модели может занять до минуты: сервер
                  загружает ансамбль.
                </Text>
              </Card>
              {!busy && (
                <Button
                  label="Продолжить"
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
                onPress={() => {
                  navigate("history");
                  void loadHistory();
                }}
              />
              <Meta>
                Уход с экрана прекращает ожидание на устройстве. Уже сохранённые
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
                body="Ваши снимки и предварительные результаты."
              />
              {!token ? (
                <Button label="Войти" onPress={() => navigate("login")} />
              ) : history.length ? (
                rows(history)
              ) : (
                <Notice
                  title="Пока нет наблюдений"
                  body="Создайте первое наблюдение — оно появится здесь после сохранения."
                />
              )}
              {cursor && (
                <Button
                  variant="secondary"
                  label="Показать ещё"
                  onPress={() => void loadHistory(true)}
                />
              )}
              <Button label="Новое наблюдение" onPress={start} />
            </>
          )}

          {screen === "model" && <ModelView api={api} />}
        </ScrollView>
        {primary && (
          <BottomNavigation.Bar
            safeAreaInsets={{ bottom: 0 }}
            navigationState={{
              index: screen === "home" ? 0 : screen === "crops" ? 1 : 2,
              routes: [
                { key: "home", title: "Главная", focusedIcon: "home-outline" },
                { key: "crops", title: "Снять фото", focusedIcon: "camera-outline" },
                { key: "history", title: "История", focusedIcon: "history" },
              ],
            }}
            onTabPress={({ route }) => {
              if (route.key === "crops") start();
              else {
                navigate(route.key as Screen);
                if (route.key === "history") void loadHistory();
              }
            }}
            style={{ backgroundColor: C.surface }}
            activeColor={C.brand}
            inactiveColor={C.muted}
          />
        )}
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

export default function App() {
  return (
    <SafeAreaProvider>
      <PaperProvider theme={theme}>
        <AppContent />
      </PaperProvider>
    </SafeAreaProvider>
  );
}

const s = StyleSheet.create({
  safe: { flex: 1, backgroundColor: C.background },
  top: {
    minHeight: 56,
    paddingHorizontal: 16,
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    borderBottomWidth: 2,
    borderBottomColor: C.text,
  },
  brandButton: { minHeight: 48, justifyContent: "center" },
  brand: { fontSize: 19, fontWeight: "600", color: C.brand, fontFamily: serif },
  topActions: { flexDirection: "row", alignItems: "center" },
  topLink: { paddingHorizontal: 8, paddingVertical: 12, minHeight: 48, justifyContent: "center" },
  topLinkText: { fontSize: 13, color: C.text },
  content: {
    padding: 16,
    paddingTop: 14,
    gap: 12,
    width: "100%",
    maxWidth: 640,
    alignSelf: "center",
    paddingBottom: 32,
  },
  body: { fontSize: 15, lineHeight: 22, color: C.text },
  muted: { fontSize: 14, lineHeight: 20, color: C.muted },
  pill: {
    alignSelf: "flex-start",
    borderRadius: 999,
    backgroundColor: C.tint,
    paddingHorizontal: 10,
    paddingVertical: 5,
  },
  pillText: { fontSize: 12, color: C.brandDark, fontWeight: "600" },
  hero: { backgroundColor: C.brand, borderRadius: 12, padding: 20, gap: 10 },
  heroTitle: {
    fontFamily: serif,
    fontSize: 27,
    lineHeight: 32,
    fontWeight: "600",
    color: C.surface,
  },
  heroBody: { fontSize: 15, lineHeight: 22, color: C.surface, opacity: 0.9 },
  sectionRow: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    marginTop: 6,
  },
  sectionTitle: { fontSize: 15, fontWeight: "700", color: C.text },
  linkText: { fontSize: 14, color: C.brand, fontWeight: "600" },
  row: {
    backgroundColor: C.surface,
    borderRadius: 12,
    borderWidth: 1,
    borderColor: C.border,
    padding: 14,
    gap: 4,
  },
  rowTop: { flexDirection: "row", justifyContent: "space-between", gap: 8 },
  rowTitle: { fontSize: 15, fontWeight: "700", color: C.text, flex: 1 },
  rowDate: { fontSize: 12, color: C.muted },
  rowStatus: { fontSize: 13, color: C.muted },
  rowNote: { fontSize: 13, color: C.muted },
  rowInline: { flexDirection: "row", justifyContent: "space-between", gap: 8 },
  chips: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  input: {
    backgroundColor: C.surface,
    borderWidth: 1,
    borderColor: C.border,
    borderRadius: 12,
    padding: 15,
    fontSize: 15,
    color: C.text,
    minHeight: 52,
  },
  photo: {
    width: "100%",
    height: 300,
    resizeMode: "contain",
    backgroundColor: C.tint,
    borderRadius: 12,
  },
  capture: {
    borderWidth: 2,
    borderColor: C.border,
    borderStyle: "dashed",
    borderRadius: 16,
    padding: 30,
    minHeight: 230,
    justifyContent: "center",
    alignItems: "center",
    gap: 12,
    backgroundColor: C.surface,
  },
  captureTitle: {
    fontFamily: serif,
    fontSize: 27,
    lineHeight: 32,
    color: C.brandDark,
    textAlign: "center",
  },
  captureHint: { fontSize: 14, color: C.muted, textAlign: "center" },
  progressText: { fontSize: 18, fontWeight: "700", color: C.text, textAlign: "center" },
});
