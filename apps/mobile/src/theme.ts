import { Platform } from "react-native";

export const C = {
  background: "#F5F8F2",
  surface: "#FFFFFF",
  surfaceAlt: "#EEF5EB",
  brand: "#1B6B3A",
  brandDark: "#104D29",
  tint: "#E4F3E6",
  lime: "#D9F5C2",
  text: "#14241A",
  muted: "#667568",
  border: "#E0E9DE",
  warning: "#FFF4DE",
  warningText: "#8A5A00",
  danger: "#B3261E",
  dangerTint: "#FDECEA",
  blue: "#2463EB",
};

export const radius = 20;

export const fonts = {
  heading: Platform.select({
    android: "sans-serif-medium",
    ios: "System",
    default: undefined,
  }),
  body: Platform.select({
    android: "sans-serif",
    ios: "System",
    default: undefined,
  }),
};

export const shadows = {
  card: {
    shadowColor: "#102A1A",
    shadowOpacity: 0.07,
    shadowRadius: 18,
    shadowOffset: { width: 0, height: 8 },
    elevation: 3,
  },
  floating: {
    shadowColor: "#0B2B17",
    shadowOpacity: 0.16,
    shadowRadius: 24,
    shadowOffset: { width: 0, height: 12 },
    elevation: 8,
  },
};
