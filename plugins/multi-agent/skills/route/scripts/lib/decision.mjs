import { applyHarnessGating } from "./gating.mjs";
import {
  loadBoundRecords,
  loadManifest,
  mergeTeamRegistryRows,
  normalizeModels,
  readJson,
  validateRegistry,
} from "./inputs.mjs";
import { modelDefaultEffort, raiseEffort } from "./route-domain.mjs";
import {
  isPairFailed,
  loadOutcomesForWorkType,
  orderedCandidateVendors,
  resolveOutcomesDir,
  selectActiveTrial,
  selectProvenOutcome,
} from "./trials.mjs";
import { clusterSources, evaluateSources, resolveConsensus } from "./trust-model.mjs";

export function computeEffectiveVendorOrder(opts, settings) {
  if (opts.vendorOrder) return opts.vendorOrder;
  const rankOf = (v) => settings.vendors[v].rank ?? Number.POSITIVE_INFINITY;
  return ["claude", "codex", "gemini"].sort((a, b) => rankOf(a) - rankOf(b));
}

export function buildRoutingOffDecision(taskType) {
  return {
    work_type: taskType,
    vendor: null,
    model: null,
    effort: null,
    basis: "routing-off",
    pair_key: null,
    sources: [],
    ties: [],
    notes: ["routing is off; no recommendation made (trials paused, trial data kept)"],
  };
}

function resolveVendorAvailability(settings, modelsByVendor, notes) {
  const skippedSilentVendors = new Set();
  const unavailableInUseVendors = new Set();
  for (const [vName, cfg] of Object.entries(settings.vendors)) {
    if (!(cfg.in_use ?? true)) {
      skippedSilentVendors.add(vName);
      continue;
    }
    if (cfg.in_use) {
      const vInfo = modelsByVendor.get(vName);
      if (!vInfo || vInfo.status !== "ok" || vInfo.ids.length === 0) {
        unavailableInUseVendors.add(vName);
        const why =
          vInfo && vInfo.reason
            ? vInfo.reason
            : vInfo && vInfo.status !== "ok"
              ? `status ${vInfo.status}`
              : "not listed in --models";
        notes.push(`${vName}: declared in use but unavailable (${why})`);
      }
    }
  }
  return { skippedSilentVendors, unavailableInUseVendors };
}

function filterActiveRows(mergedRows, settings, taskType) {
  const rowById = new Map();
  const disabledRows = new Set();
  const activeRows = [];
  for (const row of mergedRows) {
    rowById.set(row.id, row);
    const sourceOverride = settings.sources[row.id];
    const isEnabled =
      sourceOverride && typeof sourceOverride.enabled === "boolean"
        ? sourceOverride.enabled
        : (row.enabled ?? true);
    if (!isEnabled) {
      disabledRows.add(row.id);
      continue;
    }
    if (row.workloads.includes(taskType)) {
      activeRows.push(row);
    }
  }
  return { rowById, disabledRows, activeRows };
}

function selectNonClaudeCapable({
  modelsByVendor,
  excludedVendors,
  effectiveVendorOrder,
  failedOutcomes,
  taskType,
  requireImage,
  notes,
}) {
  let anyFailed = false;
  for (const vendor of orderedCandidateVendors(effectiveVendorOrder, modelsByVendor)) {
    if (vendor === "claude" || excludedVendors.has(vendor)) continue;
    const info = modelsByVendor.get(vendor);
    if (info.status !== "ok" || info.ids.length === 0) continue;
    if (requireImage && !info.image) continue;

    const defaultId = info.defaultModel && info.idCanonical.get(info.defaultModel.toLowerCase());
    for (const model of new Set(defaultId ? [defaultId, ...info.ids] : info.ids)) {
      const version = info.versionByModel.get(model.toLowerCase()) || null;
      const effort = modelDefaultEffort(info, model) || "default";
      if (!isPairFailed(failedOutcomes, { vendor, model, version, effort })) {
        return { chosen: { vendor, model, version, effort, basis: "claude-cannot" }, anyFailed };
      }
      anyFailed = true;
      notes.push(`${vendor} ${model} @ ${effort} excluded: failed trial for ${taskType}`);
    }
  }
  return { chosen: null, anyFailed };
}

function noPick(basis) {
  return { vendor: null, model: null, version: null, effort: null, basis };
}

export function assembleDecision({ opts, defaults, settings, nowDate, pluginRoot }) {
  const registry = validateRegistry(readJson(opts.registry, "registry"));
  const manifestById = loadManifest(opts.manifest);
  const modelsByVendor = normalizeModels(readJson(opts.models, "models"));

  const notes = [];
  const mergedRows = mergeTeamRegistryRows(registry, opts.registry, notes);

  if (settings.trials && (settings.trials_prove === null || settings.trials_fail === null)) {
    notes.push(
      "trials switch is on, but trials_prove and trials_fail must both be set; trials stay inactive",
    );
  }

  const { skippedSilentVendors, unavailableInUseVendors } = resolveVendorAvailability(
    settings,
    modelsByVendor,
    notes,
  );
  const { gatedVendors, claudeGated } = applyHarnessGating({
    modelsByVendor,
    skippedSilentVendors,
    unavailableInUseVendors,
    needsTools: opts.needsTools,
    use: opts.use,
    contextTokens: opts.context,
    notes,
  });
  const excludedVendors = new Set([
    ...skippedSilentVendors,
    ...unavailableInUseVendors,
    ...gatedVendors,
  ]);
  const { rowById, disabledRows, activeRows } = filterActiveRows(
    mergedRows,
    settings,
    opts.taskType,
  );
  const recordsBySource = loadBoundRecords({
    recordSpecs: opts.records,
    disabledRows,
    manifestById,
    rowById,
    taskType: opts.taskType,
    notes,
  });

  const claudeModels = modelsByVendor.get("claude");
  let claudeDefaultModel =
    settings.worker.model || (claudeModels && claudeModels.defaultModel) || defaults.model;
  if (
    claudeModels &&
    claudeModels.skippedModels.has(claudeDefaultModel.toLowerCase()) &&
    claudeModels.ids.length > 0
  ) {
    claudeDefaultModel = claudeModels.ids[0];
  }
  const claudeBaseEffort =
    settings.worker.effort || (claudeModels && claudeModels.defaultEffort) || defaults.effort;
  const claudeEffort =
    opts.taskClass === "heavy" ? raiseEffort(claudeBaseEffort) : claudeBaseEffort;
  const claudeVersion =
    (claudeModels && claudeModels.versionByModel.get(claudeDefaultModel.toLowerCase())) || null;

  const { sourcesOut, leadingEvaluations } = evaluateSources({
    activeRows,
    manifestById,
    recordsBySource,
    modelsByVendor,
    claudeModels,
    excludedVendors,
    claudeGated,
    taskType: opts.taskType,
    nowDate,
    notes,
  });

  const outcomesDir = resolveOutcomesDir(opts.stateDir, process.env, pluginRoot);
  const { proven: provenOutcomes, failed: failedOutcomes } = loadOutcomesForWorkType(
    outcomesDir,
    opts.taskType,
  );
  const effectiveVendorOrder = computeEffectiveVendorOrder(opts, settings);
  const trialsActive =
    settings.trials && settings.trials_prove !== null && settings.trials_fail !== null;

  let pick = {
    vendor: "claude",
    model: claudeDefaultModel,
    version: claudeVersion,
    effort: claudeEffort,
    basis: "default",
  };
  let tiesOut = [];

  const provenPick = selectProvenOutcome({
    provenOutcomes,
    modelsByVendor,
    excludedVendors,
    effectiveVendorOrder,
    taskType: opts.taskType,
    taskClass: opts.taskClass,
    heavyEffort: opts.heavyEffort,
    notes,
  });
  if (provenPick) pick = provenPick;

  const clusters = clusterSources(leadingEvaluations, notes);
  if (pick.basis === "default" && clusters.length >= 2) {
    const consensus = resolveConsensus({
      clusters,
      leadingEvaluations,
      modelsByVendor,
      failedOutcomes,
      claudeDefaultModel,
      claudeVersion,
      claudeEffort,
      taskType: opts.taskType,
      notes,
    });
    tiesOut = consensus.tiesOut;
    if (consensus.resolved) pick = consensus.resolved;
  }

  if (
    pick.basis === "default" &&
    opts.taskType === "image" &&
    (!claudeModels || !claudeModels.image)
  ) {
    const { chosen, anyFailed } = selectNonClaudeCapable({
      modelsByVendor,
      excludedVendors,
      effectiveVendorOrder,
      failedOutcomes,
      taskType: opts.taskType,
      requireImage: true,
      notes,
    });
    if (chosen) {
      pick = chosen;
      if (trialsActive) {
        notes.push(
          `trials active for ${opts.taskType}: review the image against the prompt and record verdict via vendor-state record`,
        );
      }
    } else if (anyFailed) {
      pick = noPick("user-choice");
      notes.push(
        `every image-capable vendor failed trial for ${opts.taskType}; no recommendation made, user chooses`,
      );
    } else {
      pick = noPick("no-capable-vendor");
      notes.push(`no image-capable vendor available for ${opts.taskType}; no recommendation made`);
    }
  }

  if (pick.basis === "default" && trialsActive) {
    const trialPick = selectActiveTrial({
      modelsByVendor,
      excludedVendors,
      effectiveVendorOrder,
      failedOutcomes,
      taskType: opts.taskType,
      taskClass: opts.taskClass,
      heavyEffort: opts.heavyEffort,
      notes,
    });
    if (trialPick) pick = trialPick;
  }

  if (pick.basis === "default" && claudeGated) {
    const { chosen, anyFailed } = selectNonClaudeCapable({
      modelsByVendor,
      excludedVendors,
      effectiveVendorOrder,
      failedOutcomes,
      taskType: opts.taskType,
      requireImage: false,
      notes,
    });
    if (chosen) {
      pick = chosen;
    } else {
      pick = noPick(anyFailed ? "user-choice" : "no-capable-vendor");
      notes.push(
        anyFailed
          ? `every capable vendor failed trial for ${opts.taskType}; no recommendation made, user chooses`
          : `no available vendor satisfies required harness tools or context window for ${opts.taskType}; no recommendation made`,
      );
    }
  } else if (pick.basis === "default" && clusters.length < 2) {
    notes.push(
      `fewer than 2 independent leading sources (${clusters.length}); keeping default claude`,
    );
  }

  return {
    work_type: opts.taskType,
    vendor: pick.vendor,
    model: pick.model,
    effort: pick.effort,
    basis: pick.basis,
    pair_key: pick.vendor
      ? `${pick.vendor}:${pick.model}:${pick.version ?? "null"}:${pick.effort}:${opts.taskType}`
      : null,
    sources: sourcesOut,
    ties: tiesOut,
    notes,
  };
}
