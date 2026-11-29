import React, { type ReactNode } from "react";
import {
  ActivityIndicator,
  Pressable,
  StyleSheet,
  Text,
  View,
  type StyleProp,
  type ViewStyle,
} from "react-native";
import { C, radius, serif } from "./theme";

export function Button({
  label,
  onPress,
  variant = "primary",
  disabled = false,
  loading = false,
  style,
}: {
  label: string;
  onPress: () => void;
  variant?: "primary" | "secondary" | "danger";
  disabled?: boolean;
  loading?: boolean;
  style?: StyleProp<ViewStyle>;
}) {
  const secondary = variant === "secondary";
  const danger = variant === "danger";
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled, busy: loading }}
      disabled={disabled || loading}
      onPress={onPress}
      style={({ pressed }) => [
        s.button,
        secondary && s.secondary,
        danger && s.danger,
        (disabled || loading) && { opacity: 0.45 },
        pressed && { opacity: 0.78 },
        style,
      ]}
    >
      {loading ? (
        <ActivityIndicator color={secondary ? C.brand : C.surface} />
      ) : (
        <Text
          style={[
            s.buttonText,
            secondary && { color: C.brandDark },
            danger && { color: C.danger },
          ]}
        >
          {label}
        </Text>
      )}
    </Pressable>
  );
}

export function Chip({
  label,
  selected,
  onPress,
  disabled = false,
}: {
  label: string;
  selected: boolean;
  onPress: () => void;
  disabled?: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="radio"
      accessibilityState={{ checked: selected, disabled }}
      disabled={disabled}
      onPress={onPress}
      style={({ pressed }) => [
        s.chip,
        selected && s.chipSelected,
        disabled && { opacity: 0.45 },
        pressed && { opacity: 0.8 },
      ]}
    >
      <Text style={[s.chipText, selected && s.chipTextSelected]}>{label}</Text>
    </Pressable>
  );
}

export function Notice({
  title,
  body,
  tone = "info",
  children,
}: {
  title?: string;
  body?: string;
  tone?: "info" | "warn" | "bad" | "good";
  children?: ReactNode;
}) {
  const background =
    tone === "warn"
      ? C.warning
      : tone === "bad"
        ? C.dangerTint
        : tone === "good"
          ? C.tint
          : C.surface;
  const color =
    tone === "warn"
      ? C.warningText
      : tone === "bad"
        ? C.danger
        : tone === "good"
          ? C.brandDark
          : C.text;
  return (
    <View style={[s.notice, { backgroundColor: background, borderColor: tone === "info" ? C.border : "transparent" }]}>
      {title && <Text style={[s.noticeTitle, { color }]}>{title}</Text>}
      {body && <Text style={[s.noticeBody, { color }]}>{body}</Text>}
      {children}
    </View>
  );
}

export function Heading({
  title,
  body,
  eyebrow,
}: {
  title: string;
  body?: string;
  eyebrow?: string;
}) {
  return (
    <View style={{ gap: 4 }}>
      {eyebrow && <Text style={s.eyebrow}>{eyebrow}</Text>}
      <Text accessibilityRole="header" style={s.heading}>
        {title}
      </Text>
      {body && <Text style={s.muted}>{body}</Text>}
    </View>
  );
}

export function Card({
  children,
  style,
}: {
  children: ReactNode;
  style?: StyleProp<ViewStyle>;
}) {
  return <View style={[s.card, style]}>{children}</View>;
}

export function Meter({
  value,
  tone = "good",
}: {
  value: number;
  tone?: "good" | "warn" | "bad";
}) {
  const color = tone === "good" ? C.brand : tone === "warn" ? "#b26a00" : C.danger;
  return (
    <View style={s.meterTrack} accessibilityRole="progressbar">
      <View
        style={[
          s.meterFill,
          { width: `${Math.max(2, Math.min(100, value * 100))}%`, backgroundColor: color },
        ]}
      />
    </View>
  );
}

export function Tag({ children }: { children: ReactNode }) {
  return (
    <View style={s.tag}>
      <Text style={s.tagText}>{children}</Text>
    </View>
  );
}

export function Label({ children }: { children: ReactNode }) {
  return <Text style={s.label}>{children}</Text>;
}

export function Meta({ children }: { children: ReactNode }) {
  return <Text style={s.meta}>{children}</Text>;
}

const s = StyleSheet.create({
  button: {
    backgroundColor: C.brand,
    borderRadius: radius,
    paddingHorizontal: 20,
    paddingVertical: 15,
    minHeight: 52,
    justifyContent: "center",
    alignItems: "center",
  },
  secondary: {
    backgroundColor: C.tint,
  },
  danger: {
    backgroundColor: C.surface,
    borderWidth: 1,
    borderColor: C.dangerTint,
  },
  buttonText: {
    fontSize: 16,
    fontWeight: "700",
    color: C.surface,
    textAlign: "center",
  },
  chip: {
    borderWidth: 1,
    borderColor: C.border,
    backgroundColor: C.surface,
    borderRadius: 999,
    paddingHorizontal: 14,
    paddingVertical: 9,
    minHeight: 40,
    justifyContent: "center",
  },
  chipSelected: { backgroundColor: C.brand, borderColor: C.brand },
  chipText: { fontSize: 15, color: C.text },
  chipTextSelected: { color: C.surface, fontWeight: "700" },
  notice: {
    borderRadius: radius,
    borderWidth: 1,
    padding: 14,
    gap: 6,
  },
  noticeTitle: { fontSize: 15, fontWeight: "700" },
  noticeBody: { fontSize: 14, lineHeight: 20 },
  heading: {
    fontFamily: serif,
    fontSize: 30,
    lineHeight: 36,
    fontWeight: "600",
    color: C.text,
  },
  eyebrow: {
    fontSize: 12,
    fontWeight: "700",
    letterSpacing: 1,
    textTransform: "uppercase",
    color: C.brand,
  },
  muted: { fontSize: 15, lineHeight: 22, color: C.muted },
  card: {
    backgroundColor: C.surface,
    borderRadius: radius,
    borderWidth: 1,
    borderColor: C.border,
    padding: 16,
    gap: 10,
  },
  meterTrack: {
    height: 9,
    borderRadius: 999,
    backgroundColor: C.border,
    overflow: "hidden",
  },
  meterFill: { height: "100%", borderRadius: 999 },
  tag: {
    borderWidth: 1,
    borderColor: C.border,
    borderRadius: 8,
    paddingHorizontal: 8,
    paddingVertical: 3,
    alignSelf: "flex-start",
  },
  tagText: { fontSize: 12, color: C.muted },
  label: { fontSize: 14, fontWeight: "700", color: C.text },
  meta: { fontSize: 12, lineHeight: 17, color: C.muted },
});
