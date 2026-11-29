import type { Schemas } from "@agrovision/api-client";
import { conditionNames } from "./flow";

export type Knowledge = Schemas["KnowledgeRead"];
export type Assessment = Schemas["AssessmentRead"];
export type AssessmentResult = Extract<
  Assessment,
  { status: "completed" }
>["result"];
export type Observation = Schemas["ObservationRead"];
export type Candidate = Schemas["Candidate"];
export type Crop = Schemas["CatalogRead"]["crops"][number];

type Tone = "good" | "warn" | "bad";

const QUALITY: Record<string, string> = {
  blurry: "Снимок может быть нерезким — переснимите лист крупнее.",
  dark: "Слишком темно — снимите лист при дневном свете.",
  overexposed: "Пересвет — избегайте прямого солнца и бликов.",
  low_resolution: "Низкое разрешение — нужен снимок от 224 px по короткой стороне.",
  no_vegetation: "В кадре мало листвы — заполните кадр листом.",
};

export function conditionKnowledge(
  knowledge: Knowledge | null,
  id: string,
) {
  return knowledge?.conditions[id.split(".").at(-1)!];
}

export function conditionName(
  knowledge: Knowledge | null,
  id: string,
  fallback?: string,
) {
  const key = id.split(".").at(-1)!;
  return (
    conditionKnowledge(knowledge, id)?.name ??
    conditionNames[key] ??
    conditionNames[id] ??
    fallback ??
    `Гипотеза модели: ${id}`
  );
}

export function cropName(
  knowledge: Knowledge | null,
  id: string,
  fallback?: string,
) {
  return knowledge?.crops[id] ?? fallback ?? id;
}

export function defaultCrop(crops: Crop[]): Crop | null {
  return (
    crops.find((crop) => crop.id === "auto" && crop.can_assess) ??
    crops.find((crop) => crop.can_assess) ??
    crops[0] ??
    null
  );
}

export function candidateName(
  knowledge: Knowledge | null,
  candidate: Candidate,
) {
  return {
    title: conditionName(knowledge, candidate.condition_id),
    crop: cropName(knowledge, candidate.crop_id),
  };
}

export function qualityLabel(flag: string) {
  return QUALITY[flag] ?? `Замечание к снимку: ${flag}`;
}

export function benchmarkFieldAccuracy(row: Record<string, unknown>) {
  return typeof row.field_acc === "number" ? row.field_acc : null;
}

export function statusLabel(status: string): { label: string; tone: Tone } {
  switch (status) {
    case "confident":
      return { label: "Предварительное совпадение", tone: "good" };
    case "uncertain":
      return { label: "Неуверенный результат", tone: "warn" };
    case "unrecognized":
      return { label: "Не удалось распознать", tone: "bad" };
    default:
      return { label: "Результат наблюдения", tone: "warn" };
  }
}

export function resultStatus(
  result: Partial<AssessmentResult> | null | undefined,
) {
  if (result?.model_status) return result.model_status;
  if (result?.outcome === "predicted") return "confident";
  if (
    result?.outcome === "unsupported_input" ||
    result?.outcome === "retake_photo"
  )
    return "unrecognized";
  return "uncertain";
}

export function resultTitle(
  result: Partial<AssessmentResult> | null | undefined,
  knowledge: Knowledge | null,
) {
  if (resultStatus(result) === "unrecognized") return "Не удалось распознать";
  if (result?.prediction)
    return conditionName(knowledge, result.prediction.condition_id);
  if (result?.candidates?.length)
    return conditionName(knowledge, result.candidates[0].condition_id);
  return "Результат наблюдения";
}

export function observationResult(
  observation: Observation,
): AssessmentResult | null {
  const completed = [...observation.assessments]
    .reverse()
    .find((assessment) => assessment.status === "completed");
  return completed?.status === "completed" ? completed.result : null;
}

export function historyLabel(
  knowledge: Knowledge | null,
  observation: Observation,
) {
  const result = observationResult(observation);
  const predicted =
    result?.prediction?.crop_id ?? result?.candidates?.[0]?.crop_id;
  const crop =
    observation.crop_id === "auto" ? (predicted ?? "auto") : observation.crop_id;
  return `${cropName(knowledge, crop, crop === "auto" ? "Авто" : undefined)} · лист`;
}
