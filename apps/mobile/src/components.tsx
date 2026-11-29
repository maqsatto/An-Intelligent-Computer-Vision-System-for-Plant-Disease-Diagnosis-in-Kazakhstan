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
import { MaterialCommunityIcons } from "@expo/vector-icons";
import { LinearGradient } from "expo-linear-gradient";
import { C, fonts, radius, shadows } from "./theme";

export type IconName = keyof typeof MaterialCommunityIcons.glyphMap;

export function Icon({
  name,
  size = 20,
  color = C.text,
}: {
  name: IconName;
  size?: number;
  color?: string;
}) {
  return <MaterialCommunityIcons name={name} size={size} color={color} />;
}

export function Button({
  label,
  onPress,
  variant = "primary",
  icon,
  disabled = false,
  loading = false,
  style,
}: {
  label: string;
  onPress: () => void;
  variant?: "primary" | "secondary" | "ghost" | "danger";
  icon?: IconName;
  disabled?: boolean;
  loading?: boolean;
  style?: StyleProp<ViewStyle>;
}) {
  const secondary = variant === "secondary";
  const ghost = variant === "ghost";
  const danger = variant === "danger";
  const foreground = secondary
    ? C.brandDark
    : ghost
      ? C.brand
      : danger
        ? C.danger
        : C.surface;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled, busy: loading }}
      disabled={disabled || loading}
      onPress={onPress}
      style={({ pressed }) => [
        s.button,
        secondary && s.secondary,
        ghost && s.ghost,
        danger && s.danger,
        !secondary && !ghost && !danger && shadows.floating,
        (disabled || loading) && { opacity: 0.45 },
        pressed && { opacity: 0.82, transform: [{ scale: 0.995 }] },
        style,
      ]}
    >
      {!secondary && !ghost && !danger && (
        <LinearGradient
          colors={["#2C8F55", C.brand]}
          start={{ x: 0, y: 0 }}
          end={{ x: 1, y: 1 }}
          style={StyleSheet.absoluteFill}
        />
      )}
      <View style={s.buttonInner}>
        {loading ? (
          <ActivityIndicator color={foreground} />
        ) : (
          <>
            {icon && <Icon name={icon} size={19} color={foreground} />}
            <Text style={[s.buttonText, { color: foreground }]}>{label}</Text>
          </>
        )}
      </View>
    </Pressable>
  );
}

export function Chip({
  label,
  selected,
  onPress,
  disabled = false,
  icon,
}: {
  label: string;
  selected: boolean;
  onPress: () => void;
  disabled?: boolean;
  icon?: IconName;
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
        disabled && { opacity: 0.4 },
        pressed && { opacity: 0.8 },
      ]}
    >
      {icon && (
        <Icon name={icon} size={15} color={selected ? C.surface : C.brand} />
      )}
      <Text style={[s.chipText, selected && s.chipTextSelected]}>{label}</Text>
    </Pressable>
  );
}

export function Notice({
  title,
  body,
  tone = "info",
  icon,
  children,
}: {
  title?: string;
  body?: string;
  tone?: "info" | "warn" | "bad" | "good";
  icon?: IconName;
  children?: ReactNode;
}) {
  const background =
    tone === "warn"
      ? C.warning
      : tone === "bad"
        ? C.dangerTint
        : tone === "good"
          ? C.tint
          : C.surfaceAlt;
  const color =
    tone === "warn"
      ? C.warningText
      : tone === "bad"
        ? C.danger
        : tone === "good"
          ? C.brandDark
          : C.text;
  const glyph =
    icon ??
    (tone === "warn"
      ? "alert-outline"
      : tone === "bad"
        ? "alert-circle-outline"
        : tone === "good"
          ? "check-circle-outline"
          : "information-outline");
  return (
    <View style={[s.notice, { backgroundColor: background }]}>
      <View style={s.noticeIcon}>
        <Icon name={glyph} size={19} color={color} />
      </View>
      <View style={{ flex: 1, gap: 4 }}>
        {title && <Text style={[s.noticeTitle, { color }]}>{title}</Text>}
        {body && <Text style={[s.noticeBody, { color }]}>{body}</Text>}
        {children}
      </View>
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
    <View style={{ gap: 7 }}>
      {eyebrow && (
        <View style={s.eyebrowPill}>
          <Text style={s.eyebrow}>{eyebrow}</Text>
        </View>
      )}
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
  shadow = true,
}: {
  children: ReactNode;
  style?: StyleProp<ViewStyle>;
  shadow?: boolean;
}) {
  return (
    <View style={[s.card, shadow && shadows.card, style]}>{children}</View>
  );
}

export function SectionHeader({
  title,
  action,
  onAction,
}: {
  title: string;
  action?: string;
  onAction?: () => void;
}) {
  return (
    <View style={s.sectionRow}>
      <Text style={s.sectionTitle}>{title}</Text>
      {action && onAction && (
        <Pressable onPress={onAction} hitSlop={8} style={s.sectionAction}>
          <Text style={s.sectionActionText}>{action}</Text>
          <Icon name="chevron-right" size={16} color={C.brand} />
        </Pressable>
      )}
    </View>
  );
}

export function Meter({
  value,
  tone = "good",
}: {
  value: number;
  tone?: "good" | "warn" | "bad";
}) {
  const colors =
    tone === "good"
      ? (["#78D39A", C.brand] as const)
      : tone === "warn"
        ? (["#FFC766", "#B26A00"] as const)
        : (["#FF8B84", C.danger] as const);
  return (
    <View style={s.meterTrack}>
      <View
        style={[
          s.meterFill,
          { width: `${Math.max(2, Math.min(100, value * 100))}%` },
        ]}
      >
        <LinearGradient
          colors={[...colors]}
          start={{ x: 0, y: 0 }}
          end={{ x: 1, y: 0 }}
          style={StyleSheet.absoluteFill}
        />
      </View>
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

export function Stat({
  value,
  label,
  icon,
}: {
  value: string;
  label: string;
  icon: IconName;
}) {
  return (
    <View style={s.stat}>
      <View style={s.statIcon}>
        <Icon name={icon} size={18} color={C.brand} />
      </View>
      <Text style={s.statValue}>{value}</Text>
      <Text style={s.statLabel}>{label}</Text>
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
    borderRadius: 18,
    minHeight: 56,
    justifyContent: "center",
    alignItems: "center",
    overflow: "hidden",
    paddingHorizontal: 20,
  },
  buttonInner: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "center",
    gap: 9,
    paddingVertical: 16,
  },
  secondary: { backgroundColor: C.surfaceAlt },
  ghost: { backgroundColor: "transparent", minHeight: 46 },
  danger: { backgroundColor: C.dangerTint },
  buttonText: { fontSize: 16, fontWeight: "700" },
  chip: {
    flexDirection: "row",
    alignItems: "center",
    gap: 6,
    borderWidth: 1,
    borderColor: C.border,
    backgroundColor: C.surface,
    borderRadius: 999,
    paddingHorizontal: 14,
    paddingVertical: 10,
    minHeight: 42,
    justifyContent: "center",
  },
  chipSelected: { backgroundColor: C.brand, borderColor: C.brand },
  chipText: { fontSize: 14, color: C.text, fontWeight: "600" },
  chipTextSelected: { color: C.surface, fontWeight: "700" },
  notice: {
    borderRadius: 18,
    padding: 14,
    flexDirection: "row",
    gap: 10,
    alignItems: "flex-start",
  },
  noticeIcon: { paddingTop: 1 },
  noticeTitle: { fontSize: 15, fontWeight: "700" },
  noticeBody: { fontSize: 14, lineHeight: 20 },
  eyebrowPill: {
    alignSelf: "flex-start",
    backgroundColor: C.tint,
    borderRadius: 999,
    paddingHorizontal: 10,
    paddingVertical: 5,
  },
  eyebrow: {
    fontSize: 11,
    fontWeight: "700",
    letterSpacing: 0.8,
    textTransform: "uppercase",
    color: C.brandDark,
  },
  heading: {
    fontFamily: fonts.heading,
    fontSize: 30,
    lineHeight: 35,
    fontWeight: "700",
    color: C.text,
    letterSpacing: -0.5,
  },
  muted: { fontSize: 15, lineHeight: 22, color: C.muted },
  card: {
    backgroundColor: C.surface,
    borderRadius: radius,
    padding: 18,
    gap: 12,
  },
  sectionRow: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    marginTop: 4,
  },
  sectionTitle: { fontSize: 18, fontWeight: "800", color: C.text },
  sectionAction: { flexDirection: "row", alignItems: "center", gap: 2 },
  sectionActionText: { fontSize: 14, fontWeight: "700", color: C.brand },
  meterTrack: {
    height: 10,
    borderRadius: 999,
    backgroundColor: C.border,
    overflow: "hidden",
  },
  meterFill: { height: "100%", borderRadius: 999, overflow: "hidden" },
  tag: {
    backgroundColor: C.surfaceAlt,
    borderRadius: 9,
    paddingHorizontal: 9,
    paddingVertical: 4,
    alignSelf: "flex-start",
  },
  tagText: { fontSize: 12, color: C.brandDark, fontWeight: "600" },
  stat: {
    flex: 1,
    backgroundColor: C.surface,
    borderRadius: 18,
    padding: 14,
    gap: 4,
    ...shadows.card,
  },
  statIcon: {
    width: 34,
    height: 34,
    borderRadius: 12,
    backgroundColor: C.tint,
    alignItems: "center",
    justifyContent: "center",
    marginBottom: 4,
  },
  statValue: { fontSize: 21, fontWeight: "800", color: C.text },
  statLabel: { fontSize: 12, color: C.muted },
  label: { fontSize: 14, fontWeight: "700", color: C.text },
  meta: { fontSize: 12, lineHeight: 17, color: C.muted },
});
