import React, { useEffect, useState } from "react";
import { ActivityIndicator, StyleSheet, Text, View } from "react-native";
import type { ApiClient, Schemas } from "@agrovision/api-client";
import { Card, Heading, Label, Meta, Notice, Tag } from "./components";
import { C } from "./theme";

const pct = (value: number) => `${(value * 100).toFixed(1)}%`;

export function ModelView({ api }: { api: ApiClient }) {
  const [model, setModel] = useState<Schemas["ModelInfoRead"] | null>(null);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const controller = new AbortController();
    setLoading(true);
    void api
      .modelInfo(controller.signal)
      .then(setModel)
      .catch((e: Error) => {
        if (e.name !== "AbortError") setError(e.message);
      })
      .finally(() => setLoading(false));
    return () => controller.abort();
  }, [api]);

  if (loading) {
    return (
      <View style={s.center}>
        <ActivityIndicator size="large" color={C.brand} />
        <Text style={s.muted}>Загружаем сведения о модели…</Text>
      </View>
    );
  }
  if (error || !model) {
    return (
      <Notice
        tone="warn"
        title="Модель недоступна"
        body={error || "Сервер не вернул сведения о модели."}
      />
    );
  }

  const metrics =
    model.metrics && typeof model.metrics === "object"
      ? Object.entries(model.metrics).filter(
          ([, value]) => value && typeof value === "object",
        )
      : [];
  const benchmark = (model.benchmark ?? [])
    .filter((row) => row && typeof row === "object")
    .slice(0, 8);

  return (
    <View style={s.wrap}>
      <Heading
        eyebrow="Модель"
        title={model.name}
        body={`${model.architecture} · версия ${model.version}`}
      />
      <Notice
        tone="warn"
        title="Исследовательский прототип"
        body="Метрики измерены на открытых наборах. Фотографий из Казахстана в обучении не было; результат не является подтверждённым диагнозом."
      />
      {model.trained_on && (
        <Card>
          <Label>На чём обучалась</Label>
          <Text style={s.body}>{model.trained_on}</Text>
        </Card>
      )}

      {metrics.length > 0 && (
        <Card>
          <Label>Метрики</Label>
          {metrics.map(([name, value]) => {
            const row = value as Record<string, unknown>;
            const accuracy = typeof row.acc === "number" ? row.acc : null;
            const f1 =
              typeof row.macro_f1 === "number" ? row.macro_f1 : null;
            const n = typeof row.n === "number" ? row.n : null;
            return (
              <View key={name} style={s.metricRow}>
                <View style={{ flex: 1 }}>
                  <Text style={s.metricName}>{metricName(name)}</Text>
                  {n !== null && <Meta>{n} фото</Meta>}
                </View>
                <View style={{ alignItems: "flex-end" }}>
                  {accuracy !== null && (
                    <Text style={s.metricValue}>{pct(accuracy)}</Text>
                  )}
                  {f1 !== null && <Meta>Macro-F1 {f1.toFixed(3)}</Meta>}
                </View>
              </View>
            );
          })}
        </Card>
      )}

      {benchmark.length > 0 && (
        <Card>
          <Label>Сравнение архитектур</Label>
          <View style={s.tableHead}>
            <Text style={[s.th, { flex: 2 }]}>Модель</Text>
            <Text style={s.th}>Test F1</Text>
            <Text style={s.th}>Поле</Text>
          </View>
          {benchmark.map((raw, index) => {
            const row = raw as Record<string, unknown>;
            const name = String(row.model ?? row.run ?? "").split(".")[0];
            const testF1 =
              typeof row.test_f1 === "number" ? row.test_f1 : null;
            const wild =
              typeof row.wild_legacy === "number" ? row.wild_legacy : null;
            return (
              <View key={`${name}-${index}`} style={s.tableRow}>
                <Text numberOfLines={1} style={[s.td, { flex: 2 }]}>
                  {name}
                </Text>
                <Text style={s.td}>{testF1?.toFixed(3) ?? "—"}</Text>
                <Text style={s.td}>{wild === null ? "—" : pct(wild)}</Text>
              </View>
            );
          })}
          <Meta>
            Test F1 — лабораторная выборка; «Поле» — независимые полевые фото.
            Высокая лабораторная метрика не переносится автоматически на поле.
          </Meta>
        </Card>
      )}

      <Card>
        <Label>Поддерживаемые культуры</Label>
        {model.crops.map((crop) => (
          <View key={crop.id} style={s.cropBlock}>
            <Text style={s.cropName}>{crop.name}</Text>
            <View style={s.tags}>
              {crop.conditions.map((condition) => (
                <Tag key={condition.label}>{condition.condition_name}</Tag>
              ))}
            </View>
          </View>
        ))}
      </Card>

      {(model.limitations ?? []).length > 0 && (
        <Card>
          <Label>Ограничения</Label>
          {(model.limitations ?? []).map((limitation) => (
            <Text key={limitation} style={s.body}>
              • {limitation}
            </Text>
          ))}
        </Card>
      )}

      <Meta>
        Порог уверенной гипотезы: {model.thresholds.confident ?? "—"}; порог
        «не распознано»: {model.thresholds.other_threshold ?? "—"}.
      </Meta>
    </View>
  );
}

function metricName(key: string) {
  return (
    {
      val: "Валидационная выборка",
      test: "Лабораторная тестовая выборка",
      field_test: "Полевые фото (PlantDoc)",
      wild_test: "Независимые фото из интернета",
    }[key] ?? key
  );
}

const s = StyleSheet.create({
  wrap: { gap: 12 },
  center: { paddingVertical: 40, alignItems: "center", gap: 12 },
  muted: { color: C.muted },
  body: { fontSize: 15, lineHeight: 22, color: C.text },
  metricRow: {
    flexDirection: "row",
    alignItems: "center",
    paddingVertical: 8,
    borderBottomWidth: 1,
    borderBottomColor: C.border,
    gap: 12,
  },
  metricName: { fontSize: 14, color: C.text, fontWeight: "600" },
  metricValue: { fontSize: 18, fontWeight: "700", color: C.brand },
  tableHead: {
    flexDirection: "row",
    gap: 8,
    borderBottomWidth: 1,
    borderBottomColor: C.border,
    paddingBottom: 6,
  },
  tableRow: {
    flexDirection: "row",
    gap: 8,
    paddingVertical: 6,
    borderBottomWidth: 1,
    borderBottomColor: C.border,
  },
  th: { flex: 1, fontSize: 11, color: C.muted, fontWeight: "700", textAlign: "right" },
  td: { flex: 1, fontSize: 12, color: C.text, textAlign: "right" },
  cropBlock: { gap: 6, paddingVertical: 4 },
  cropName: { fontSize: 14, fontWeight: "700", color: C.text },
  tags: { flexDirection: "row", flexWrap: "wrap", gap: 4 },
});
