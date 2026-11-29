import React, { useEffect, useState } from "react";
import { Image, Pressable, StyleSheet, Text, View } from "react-native";
import type { ApiClient, Schemas } from "@agrovision/api-client";
import { historyLabel, type Knowledge } from "./knowledge";
import { Icon } from "./components";
import { C, shadows } from "./theme";

const STATUS: Record<
  string,
  { label: string; color: string; background: string }
> = {
  queued: { label: "В очереди", color: C.warningText, background: C.warning },
  running: { label: "Анализируется", color: C.warningText, background: C.warning },
  completed: { label: "Готово", color: C.brandDark, background: C.tint },
  failed: { label: "Ошибка", color: C.danger, background: C.dangerTint },
};

export function HistoryCard({
  api,
  knowledge,
  observation,
  onPress,
  compact = false,
}: {
  api: ApiClient;
  knowledge: Knowledge | null;
  observation: Schemas["ObservationRead"];
  onPress: () => void;
  compact?: boolean;
}) {
  const [image, setImage] = useState<{
    uri: string;
    headers?: Record<string, string>;
  } | null>(null);
  const last = observation.assessments.at(-1);
  const status = STATUS[last?.status ?? ""] ?? {
    label: "Без анализа",
    color: C.muted,
    background: C.surfaceAlt,
  };
  const photo = observation.photos.find((item) => item.status === "ready");

  useEffect(() => {
    if (!photo) return;
    let current = true;
    void api
      .contentUrl(photo.id)
      .then((url) => {
        if (current) setImage(api.privateImage(url.url));
      })
      .catch(() => {});
    return () => {
      current = false;
    };
  }, [api, observation.id, photo?.id]);

  return (
    <Pressable
      accessibilityRole="button"
      onPress={onPress}
      style={({ pressed }) => [
        s.card,
        compact && s.compact,
        pressed && { opacity: 0.84, transform: [{ scale: 0.995 }] },
      ]}
    >
      {image ? (
        <Image source={image} style={s.thumb} accessibilityLabel="Фото листа" />
      ) : (
        <View style={[s.thumb, s.placeholder]}>
          <Icon name="leaf" size={24} color={C.brand} />
        </View>
      )}
      <View style={s.main}>
        <Text numberOfLines={1} style={s.title}>
          {historyLabel(knowledge, observation)}
        </Text>
        <View style={s.metaRow}>
          <View style={[s.status, { backgroundColor: status.background }]}>
            <Text style={[s.statusText, { color: status.color }]}>
              {status.label}
            </Text>
          </View>
          <Text style={s.date}>
            {new Date(observation.captured_at).toLocaleDateString("ru-RU", {
              day: "numeric",
              month: "short",
            })}
          </Text>
        </View>
        {observation.notes && !compact && (
          <Text numberOfLines={1} style={s.note}>
            {observation.notes}
          </Text>
        )}
      </View>
      <Icon name="chevron-right" size={20} color={C.muted} />
    </Pressable>
  );
}

const s = StyleSheet.create({
  card: {
    flexDirection: "row",
    alignItems: "center",
    gap: 14,
    padding: 12,
    backgroundColor: C.surface,
    borderRadius: 18,
    ...shadows.card,
  },
  compact: { paddingVertical: 10 },
  thumb: {
    width: 62,
    height: 62,
    borderRadius: 14,
    backgroundColor: C.surfaceAlt,
  },
  placeholder: { alignItems: "center", justifyContent: "center" },
  main: { flex: 1, gap: 6 },
  title: { fontSize: 15, fontWeight: "700", color: C.text },
  metaRow: { flexDirection: "row", alignItems: "center", gap: 8 },
  status: { borderRadius: 999, paddingHorizontal: 8, paddingVertical: 3 },
  statusText: { fontSize: 11, fontWeight: "700" },
  date: { fontSize: 12, color: C.muted },
  note: { fontSize: 12, color: C.muted },
});
