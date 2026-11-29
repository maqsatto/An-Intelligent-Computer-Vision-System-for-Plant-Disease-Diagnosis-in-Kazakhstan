import { Platform } from "react-native";

export const C = {
  background: "#f4f7f2",
  surface: "#ffffff",
  brand: "#1f7a45",
  brandDark: "#165c34",
  tint: "#e5f3ea",
  text: "#14281d",
  muted: "#5d6f63",
  border: "#dfe7dc",
  warning: "#fff3dc",
  warningText: "#8a5200",
  danger: "#b3261e",
  dangerTint: "#fde8e6",
  blue: "#1d5fa8",
};

export const serif = Platform.select({
  android: "serif",
  ios: "Georgia",
  default: "serif",
});

export const radius = 12;
