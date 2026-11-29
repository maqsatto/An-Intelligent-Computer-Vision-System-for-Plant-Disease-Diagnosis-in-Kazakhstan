import { test } from "node:test";
import assert from "node:assert/strict";
import {
  benchmarkFieldAccuracy,
  candidateName,
  conditionKnowledge,
  conditionName,
  defaultCrop,
  historyLabel,
  qualityLabel,
  resultStatus,
  resultTitle,
  statusLabel,
} from "../src/knowledge";

const K = {
  crops: {
    wheat: "Пшеница",
    tomato: "Томат",
  },
  conditions: {
    stripe_rust: {
      name: "Жёлтая (полосатая) ржавчина",
      healthy: false,
      summary: "Грибная болезнь.",
      symptoms: "Жёлтые пустулы.",
      actions: ["Сообщите агроному."],
    },
    healthy: {
      name: "Здоровый лист",
      healthy: true,
      actions: [],
    },
  },
} as any;

const candidate = {
  class_id: "tomato__late_blight",
  crop_id: "tomato",
  condition_id: "late_blight",
  score: 0.91,
  score_kind: "calibrated_probability",
  score_space: "crop_conditional",
} as any;

test("condition names use shared knowledge with stable fallbacks", () => {
  assert.equal(conditionName(K, "stripe_rust"), "Жёлтая (полосатая) ржавчина");
  assert.equal(conditionName(K, "wheat.stripe_rust"), "Жёлтая (полосатая) ржавчина");
  assert.equal(conditionName(K, "late_blight"), "Возможный фитофтороз");
  assert.equal(conditionKnowledge(K, "healthy")?.healthy, true);
});

test("candidate labels carry crop and condition", () => {
  assert.deepEqual(candidateName(K, candidate), {
    title: "Возможный фитофтороз",
    crop: "Томат",
  });
});

test("benchmark field column uses field_acc, not legacy wild data", () => {
  assert.equal(
    benchmarkFieldAccuracy({ field_acc: 0.767, wild_legacy: 0.669 }),
    0.767,
  );
  assert.equal(benchmarkFieldAccuracy({ wild_legacy: 0.669 }), null);
});

test("quality flags are human readable", () => {
  assert.match(qualityLabel("blurry"), /резк/i);
  assert.match(qualityLabel("dark"), /темн/i);
  assert.match(qualityLabel("no_vegetation"), /листв/i);
  assert.match(qualityLabel("unknown_flag"), /unknown_flag/);
});

test("status labels and result status are explicit", () => {
  assert.equal(statusLabel("confident").tone, "good");
  assert.equal(statusLabel("uncertain").tone, "warn");
  assert.equal(statusLabel("unrecognized").tone, "bad");
  assert.equal(resultStatus({ model_status: "confident" } as any), "confident");
  assert.equal(resultStatus({ outcome: "unsupported_input" } as any), "unrecognized");
  assert.equal(resultStatus({ outcome: "inconclusive" } as any), "uncertain");
});

test("unrecognized result never gets a disease title", () => {
  assert.equal(resultTitle({ model_status: "unrecognized", candidates: [] } as any, K), "Не удалось распознать");
  assert.equal(
    resultTitle(
      {
        model_status: "confident",
        prediction: { ...candidate, condition_id: "stripe_rust", crop_id: "wheat" },
      } as any,
      K,
    ),
    "Жёлтая (полосатая) ржавчина",
  );
});

test("default crop never starts on an unavailable auto entry", () => {
  const legacy = [
    { id: "auto", can_assess: false },
    { id: "wheat", can_assess: true },
    { id: "maize", can_assess: false },
  ] as any;
  assert.equal(defaultCrop(legacy)?.id, "wheat");
  const kz = [
    { id: "auto", can_assess: true },
    { id: "wheat", can_assess: true },
  ] as any;
  assert.equal(defaultCrop(kz)?.id, "auto");
  assert.equal(defaultCrop([]), null);
});

test("auto history uses the latest predicted crop", () => {
  const observation = {
    crop_id: "auto",
    assessments: [
      {
        status: "completed",
        result: { prediction: candidate, candidates: [candidate] },
      },
    ],
  } as any;
  assert.equal(historyLabel(K, observation), "Томат · лист");
  assert.equal(historyLabel(K, { crop_id: "wheat", assessments: [] } as any), "Пшеница · лист");
  assert.equal(historyLabel(K, { crop_id: "auto", assessments: [] } as any), "Авто · лист");
});
