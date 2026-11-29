import React, { useEffect, useState } from "react";
import { Image, StyleSheet, Text, TextInput, View } from "react-native";
import type { Schemas } from "@agrovision/api-client";
import {
  candidateName,
  conditionKnowledge,
  cropName,
  qualityLabel,
  resultStatus,
  resultTitle,
  statusLabel,
  type Assessment,
  type Knowledge,
} from "./knowledge";
import { Button, Card, Icon, Label, Meter, Meta, Notice } from "./components";
import { C, fonts, radius } from "./theme";

const pct = (value: number | null | undefined) =>
  value == null ? "—" : `${Math.min(value * 100, 99.9).toFixed(1)}%`;

export function ResultView({
  assessment,
  image,
  knowledge,
  busy,
  feedback,
  feedbackSent,
  onFeedbackChange,
  onFeedback,
  onNew,
  onHistory,
  onDelete,
  showDelete,
  onRetry,
  onResume,
}: {
  assessment: Assessment | null;
  image: { uri: string; headers?: Record<string, string> } | null;
  knowledge: Knowledge | null;
  busy: boolean;
  feedback: string;
  feedbackSent: boolean;
  onFeedbackChange: (value: string) => void;
  onFeedback: (helpful: boolean | null, suspected: boolean) => void;
  onNew: () => void;
  onHistory: () => void;
  onDelete: () => void;
  showDelete: boolean;
  onRetry: () => void;
  onResume: () => void;
}) {
  const [showCam, setShowCam] = useState(false);
  useEffect(() => setShowCam(false), [assessment?.id]);

  const result = assessment?.status === "completed" ? assessment.result : null;
  const status = resultStatus(result);
  const mismatchNeedsCrop = Boolean(
    result?.crop_mismatch && status !== "confident",
  );
  const statusCopy = mismatchNeedsCrop
    ? { label: "Нужно уточнить культуру", tone: "warn" as const }
    : statusLabel(status);
  const top = result?.prediction ?? result?.candidates?.[0] ?? null;
  const knowledgeEntry = top
    ? conditionKnowledge(knowledge, top.condition_id)
    : undefined;
  const others =
    result?.candidates
      .filter((candidate) => candidate.class_id !== top?.class_id)
      .slice(0, 2) ?? [];
  const shownCandidates = mismatchNeedsCrop
    ? (result?.candidates ?? [])
    : others;

  return (
    <View style={s.wrap}>
      {assessment?.status === "failed" ? (
        <>
          <Notice
            tone="bad"
            title="Не удалось обработать снимок"
            body={
              assessment.error?.message ??
              "Техническая ошибка сервиса. Фото сохранено в истории."
            }
          />
          <Notice
            tone="warn"
            title="Это технический сбой"
            body="Ошибка обработки ничего не говорит о состоянии растения."
          />
          {assessment.error?.retryable && (
            <Button label="Создать новую попытку" onPress={onRetry} />
          )}
        </>
      ) : assessment?.status === "queued" || assessment?.status === "running" ? (
        <>
          <Notice
            title="Оценка ещё выполняется"
            body="Сервер продолжает обработку. Можно вернуться к истории и открыть результат позже."
          />
          <Button label="Продолжить ожидание" onPress={onResume} />
        </>
      ) : result ? (
        <>
          <View style={s.statusRow}>
            <View
              style={[
                s.statusPill,
                statusCopy.tone === "good"
                  ? s.statusGood
                  : statusCopy.tone === "warn"
                    ? s.statusWarn
                    : s.statusBad,
              ]}
            >
              <Icon
                name={
                  statusCopy.tone === "good"
                    ? "check-decagram-outline"
                    : statusCopy.tone === "warn"
                      ? "help-circle-outline"
                      : "alert-circle-outline"
                }
                size={16}
                color={
                  statusCopy.tone === "good"
                    ? C.brandDark
                    : statusCopy.tone === "warn"
                      ? C.warningText
                      : C.danger
                }
              />
              <Text
                style={[
                  s.statusText,
                  statusCopy.tone === "good"
                    ? { color: C.brandDark }
                    : statusCopy.tone === "warn"
                      ? { color: C.warningText }
                      : { color: C.danger },
                ]}
              >
                {statusCopy.label}
              </Text>
            </View>
          </View>

          <Text accessibilityRole="header" style={s.title}>
            {mismatchNeedsCrop
              ? "Похоже, выбрана другая культура"
              : resultTitle(result, knowledge)}
          </Text>
          {mismatchNeedsCrop && result.crop_mismatch ? (
            <Text style={s.cropLine}>
              На фото, вероятно,{" "}
              {cropName(knowledge, result.crop_mismatch.crop_id)}
            </Text>
          ) : (
            top && (
              <Text style={s.cropLine}>
                {status === "unrecognized"
                  ? `Культура: ${cropName(knowledge, top.crop_id)}`
                  : `${knowledgeEntry?.healthy ? "Здоровый вид" : "Гипотеза по листу"} · ${cropName(knowledge, top.crop_id)}`}
              </Text>
            )
          )}

          {image && (
            <Image
              source={image}
              style={s.photo}
              accessibilityLabel="Сохранённый снимок листа"
            />
          )}

          {top && status !== "unrecognized" && !mismatchNeedsCrop && (
            <Card style={s.scoreCard}>
              <View style={s.scoreTop}>
                <View style={{ flex: 1, gap: 3 }}>
                  <Label>Совпадение по признакам</Label>
                  <Meta>
                    Калиброванная вероятность класса, не диагноз.
                  </Meta>
                </View>
                <Text style={s.score}>{pct(top.score)}</Text>
              </View>
              <Meter
                value={top.score ?? 0}
                tone={status === "confident" ? "good" : "warn"}
              />
            </Card>
          )}

          {result.crop_mismatch && (
            <Notice
              tone="warn"
              title="Проверьте выбранную культуру"
              body={`Фото больше похоже на «${cropName(
                knowledge,
                result.crop_mismatch.crop_id,
              )}» (${pct(result.crop_mismatch.probability)}). Если это ошибка, выберите другую культуру.`}
            />
          )}

          {result.quality.flags.map((flag) => (
            <Notice key={flag} tone="warn" body={qualityLabel(flag)} />
          ))}

          {status === "unrecognized" &&
            !mismatchNeedsCrop &&
            (result.next_action === "select_supported_crop" ||
            result.reason_codes.includes("unsupported_crop_or_organ") ? (
              <Notice
                tone="warn"
                title="Выберите другую культуру"
                body="Для выбранной культуры анализ не выполнялся. Вернитесь к выбору культуры и попробуйте снова."
              />
            ) : (
              <Notice
                tone="warn"
                title="Нужен другой снимок"
                body="Снимите один лист крупным планом при мягком дневном свете. Убедитесь, что в кадре именно лист растения, а не фон или другой объект."
              />
            ))}

          {status === "uncertain" &&
            !mismatchNeedsCrop &&
            result.next_action === "consult_expert" && (
              <Notice
                tone="warn"
                title="Стоит обсудить с агрономом"
                body="Модель не дала достаточно устойчивого совпадения. Сохраните наблюдение и покажите снимок специалисту."
              />
            )}

          {status !== "unrecognized" && !mismatchNeedsCrop && knowledgeEntry && (
            <Card>
              <View style={s.adviceHead}>
                <View style={s.adviceIcon}>
                  <Icon name="sprout" size={20} color={C.brand} />
                </View>
                <Label>{knowledgeEntry.name}</Label>
              </View>
              {knowledgeEntry.summary && (
                <Text style={s.body}>{knowledgeEntry.summary}</Text>
              )}
              {knowledgeEntry.symptoms && (
                <>
                  <Text style={s.subhead}>Что видно на листе</Text>
                  <Text style={s.body}>{knowledgeEntry.symptoms}</Text>
                </>
              )}
              {knowledgeEntry.actions?.length ? (
                <>
                  <Text style={s.subhead}>Что сделать дальше</Text>
                  {knowledgeEntry.actions.map((action) => (
                    <View key={action} style={s.actionRow}>
                      <Icon
                        name="check-circle-outline"
                        size={16}
                        color={C.brand}
                      />
                      <Text style={s.action}>{action}</Text>
                    </View>
                  ))}
                </>
              ) : null}
            </Card>
          )}

          {shownCandidates.length > 0 && (
            <Card>
              <Label>
                {mismatchNeedsCrop
                  ? "Гипотезы для выбранной культуры"
                  : "Другие гипотезы"}
              </Label>
              {shownCandidates.map((candidate) => {
                const named = candidateName(knowledge, candidate);
                return (
                  <View key={candidate.class_id} style={s.other}>
                    <View style={s.otherTop}>
                      <Text style={s.body}>
                        {named.crop}: {named.title}
                      </Text>
                      <Text style={s.meta}>{pct(candidate.score)}</Text>
                    </View>
                    <Meter value={candidate.score ?? 0} tone="warn" />
                  </View>
                );
              })}
            </Card>
          )}

          {result.attention_image && (
            <Card>
              <Label>Куда смотрела модель</Label>
              {showCam ? (
                <>
                  <Image
                    source={{ uri: result.attention_image }}
                    style={s.cam}
                    accessibilityLabel="Карта внимания модели на листе"
                  />
                  <Meta>
                    Тёплые участки сильнее влияли на выбранную гипотезу. Карта
                    объясняет модель, а не подтверждает болезнь.
                  </Meta>
                </>
              ) : (
                <Button
                  variant="secondary"
                  label="Показать карту внимания"
                  icon="image-filter-center-focus"
                  onPress={() => setShowCam(true)}
                />
              )}
            </Card>
          )}

          <Card>
            <Label>Был ли результат полезен?</Label>
            {feedbackSent ? (
              <Notice
                tone="good"
                title="Спасибо, отзыв сохранён"
                body="Отзыв помогает оценить систему и не меняет результат модели."
              />
            ) : (
              <>
                <TextInput
                  accessibilityLabel="Комментарий к результату"
                  style={s.input}
                  value={feedback}
                  onChangeText={onFeedbackChange}
                  maxLength={1000}
                  placeholder="Комментарий об ошибке или результате"
                  placeholderTextColor={C.muted}
                />
                <Button
                  variant="secondary"
                  disabled={busy}
                  label="Результат полезен"
                  onPress={() => onFeedback(true, false)}
                />
                <Button
                  variant="secondary"
                  disabled={busy}
                  label="Сообщить о возможной ошибке"
                  onPress={() => onFeedback(null, true)}
                />
              </>
            )}
          </Card>

          <Meta>
            Модель: {assessment?.model.version} · политика{" "}
            {assessment?.model.decision_policy_version}
          </Meta>
          <Text style={s.disclaimer}>
            Результат носит ориентировочный характер и не заменяет осмотр
            агронома или лабораторный анализ.
          </Text>
        </>
      ) : (
        <>
          <HeadingSaved text="Наблюдение сохранено" />
          <Text style={s.body}>
            Фото и заметка находятся в вашей истории. Для этой культуры анализ
            не выполнялся.
          </Text>
          {image && <Image source={image} style={s.photo} />}
        </>
      )}

      <Button
        label="Новое наблюдение"
        icon="camera-plus-outline"
        onPress={onNew}
      />
      <Button
        variant="secondary"
        label="К истории"
        icon="history"
        onPress={onHistory}
      />
      {showDelete && (
        <Button
          variant="danger"
          label="Удалить наблюдение"
          icon="trash-can-outline"
          onPress={onDelete}
        />
      )}
    </View>
  );
}

function HeadingSaved({ text }: { text: string }) {
  return <Text style={s.title}>{text}</Text>;
}

const s = StyleSheet.create({
  wrap: { gap: 14 },
  statusRow: {
    flexDirection: "row",
    flexWrap: "wrap",
    gap: 8,
    alignItems: "center",
  },
  statusPill: {
    flexDirection: "row",
    alignItems: "center",
    gap: 6,
    borderRadius: 999,
    paddingHorizontal: 12,
    paddingVertical: 7,
  },
  statusGood: { backgroundColor: C.tint },
  statusWarn: { backgroundColor: C.warning },
  statusBad: { backgroundColor: C.dangerTint },
  statusText: { fontSize: 13, fontWeight: "700" },
  title: {
    fontFamily: fonts.heading,
    fontSize: 30,
    lineHeight: 35,
    fontWeight: "700",
    color: C.text,
    letterSpacing: -0.5,
  },
  cropLine: { fontSize: 14, color: C.muted },
  photo: {
    width: "100%",
    height: 300,
    resizeMode: "contain",
    backgroundColor: C.surfaceAlt,
    borderRadius: 24,
  },
  scoreCard: { gap: 10 },
  scoreTop: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    gap: 12,
  },
  score: { fontSize: 30, fontWeight: "800", color: C.brand, letterSpacing: -1 },
  body: { fontSize: 15, lineHeight: 22, color: C.text },
  subhead: {
    fontSize: 14,
    fontWeight: "700",
    color: C.brandDark,
    marginTop: 4,
  },
  adviceHead: { flexDirection: "row", alignItems: "center", gap: 9 },
  adviceIcon: {
    width: 34,
    height: 34,
    borderRadius: 11,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
  },
  actionRow: { flexDirection: "row", alignItems: "flex-start", gap: 8 },
  action: { flex: 1, fontSize: 14, lineHeight: 20, color: C.text },
  other: { gap: 6 },
  otherTop: { flexDirection: "row", justifyContent: "space-between", gap: 8 },
  meta: { fontSize: 13, color: C.muted },
  cam: {
    width: "100%",
    height: 280,
    resizeMode: "contain",
    borderRadius: 20,
  },
  input: {
    backgroundColor: C.surfaceAlt,
    borderRadius: 14,
    padding: 14,
    fontSize: 15,
    color: C.text,
    minHeight: 52,
  },
  disclaimer: { fontSize: 12, lineHeight: 17, color: C.muted },
});

