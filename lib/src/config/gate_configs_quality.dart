part of 'config.dart';

// The quality-gate config classes: post-0.25 gates that flag
// suspicious logic shapes rather than size or resource budgets.
// Split from gate_configs.dart to stay under the `loc` cap.
// ignore_for_file: annotate_overrides

/// Identical branch conditions gate settings (`identical_branches`).
class IdenticalBranchesGateConfig implements GateConfigFlags {
  /// Whether the gate is enabled.
  final bool enabled;

  /// Whether violations fail the run or are reported as warnings.
  /// Defaults to `warning`: reordered operands compare equal only when
  /// they are side-effect free, which pure syntax cannot prove.
  final GateSeverity severity;

  /// Whether `// crap:ignore` comments may suppress violations of this
  /// gate. Disabled by default — suppression must be opted into.
  final bool ignorable;

  /// Creates an [IdenticalBranchesGateConfig].
  const IdenticalBranchesGateConfig({
    this.enabled = true,
    this.severity = GateSeverity.warning,
    this.ignorable = false,
  });
}

/// Enum name contract gate settings (`enum_name_contract`).
class EnumNameContractGateConfig implements GateConfigFlags {
  /// Whether the gate is enabled.
  final bool enabled;

  /// Whether violations fail the run or are reported as warnings.
  final GateSeverity severity;

  /// Whether `// crap:ignore` comments may suppress violations of this
  /// gate. Disabled by default — suppression must be opted into.
  final bool ignorable;

  /// Creates an [EnumNameContractGateConfig].
  const EnumNameContractGateConfig({
    this.enabled = true,
    this.severity = GateSeverity.warning,
    this.ignorable = false,
  });
}

/// Collapsible flow gate settings (`collapsible_flow`).
class CollapsibleFlowGateConfig implements GateConfigFlags {
  /// Whether the gate is enabled.
  final bool enabled;

  /// Whether violations fail the run or are reported as warnings.
  final GateSeverity severity;

  /// Whether `// crap:ignore` comments may suppress violations of this
  /// gate. Disabled by default — suppression must be opted into.
  final bool ignorable;

  /// Creates a [CollapsibleFlowGateConfig].
  const CollapsibleFlowGateConfig({
    this.enabled = true,
    this.severity = GateSeverity.warning,
    this.ignorable = false,
  });
}

/// Redundant else gate settings (`redundant_else`).
///
/// Split from `collapsible_flow` (issue #40): flagging an `else` after
/// an always-exiting then-branch (and the chain-flattening hint) is
/// style flattening, not complexity reduction, and applying that
/// guidance inside loop walks has produced control-flow regressions —
/// the findings are reported but do not fail the run unless a config
/// explicitly raises the severity.
class RedundantElseGateConfig implements GateConfigFlags {
  /// Whether the gate is enabled.
  final bool enabled;

  /// Whether violations fail the run or are reported as warnings.
  /// Defaults to `warning`: every finding is correct code and the
  /// dedent/flatten rewrite needs a per-site fall-through proof (the
  /// finding text carries the loop-context caveat).
  final GateSeverity severity;

  /// Whether `// crap:ignore` comments may suppress violations of this
  /// gate. Disabled by default — suppression must be opted into.
  final bool ignorable;

  /// Creates a [RedundantElseGateConfig].
  const RedundantElseGateConfig({
    this.enabled = true,
    this.severity = GateSeverity.warning,
    this.ignorable = false,
  });
}

/// Non-null assertion gate settings (`non_null_assertion`).
class NonNullAssertionGateConfig implements GateConfigFlags {
  /// Whether the gate is enabled.
  final bool enabled;

  /// Whether violations fail the run or are reported as warnings.
  /// Defaults to `warning`: on an existing codebase every removed `!`
  /// needs a per-site nullability audit.
  final GateSeverity severity;

  /// Whether `// crap:ignore` comments may suppress violations of this
  /// gate. Disabled by default — suppression must be opted into.
  final bool ignorable;

  /// Creates a [NonNullAssertionGateConfig].
  const NonNullAssertionGateConfig({
    this.enabled = true,
    this.severity = GateSeverity.warning,
    this.ignorable = false,
  });
}

/// The quality-gate subgroup of [GatesConfig]: the post-0.25 gates
/// that flag suspicious logic shapes rather than size or resource
/// budgets. Grouping keeps the [GatesConfig] constructor under the
/// `method_size` parameter cap; the YAML keys stay top-level
/// (`gates.string_hazards`, not `gates.quality.string_hazards`).
class QualityGatesConfig {
  /// String literal hazards gate (`string_hazards`).
  final StringHazardsGateConfig stringHazards;

  /// Identical branch conditions gate (`identical_branches`).
  final IdenticalBranchesGateConfig identicalBranches;

  /// Enum name contract gate (`enum_name_contract`).
  final EnumNameContractGateConfig enumNameContract;

  /// Collapsible flow gate (`collapsible_flow`).
  final CollapsibleFlowGateConfig collapsibleFlow;

  /// Redundant else gate (`redundant_else`).
  final RedundantElseGateConfig redundantElse;

  /// Non-null assertion gate (`non_null_assertion`).
  final NonNullAssertionGateConfig nonNullAssertion;

  /// Implicit state machine gate (`implicit_state`).
  final ImplicitStateGateConfig implicitState;

  /// Creates a [QualityGatesConfig].
  const QualityGatesConfig({
    this.stringHazards = const StringHazardsGateConfig(),
    this.identicalBranches = const IdenticalBranchesGateConfig(),
    this.enumNameContract = const EnumNameContractGateConfig(),
    this.collapsibleFlow = const CollapsibleFlowGateConfig(),
    this.redundantElse = const RedundantElseGateConfig(),
    this.nonNullAssertion = const NonNullAssertionGateConfig(),
    this.implicitState = const ImplicitStateGateConfig(),
  });
}

/// String literal hazard gate settings (`string_hazards`).
class StringHazardsGateConfig implements GateConfigFlags {
  /// Whether the gate is enabled.
  final bool enabled;

  /// Whether violations fail the run or are reported as warnings.
  final GateSeverity severity;

  /// Whether `// crap:ignore` comments may suppress violations of this
  /// gate. Disabled by default — suppression must be opted into.
  final bool ignorable;

  /// Creates a [StringHazardsGateConfig].
  const StringHazardsGateConfig({
    this.enabled = true,
    this.severity = GateSeverity.warning,
    this.ignorable = false,
  });
}

/// Implicit state machine gate settings (`implicit_state`).
class ImplicitStateGateConfig implements GateConfigFlags {
  /// Whether the gate is enabled.
  final bool enabled;

  /// Whether violations fail the run or are reported as warnings.
  /// Defaults to `warning`: the detections are name-shape heuristics on
  /// parsed sources, so adoption on an existing codebase starts with an
  /// audit (explicit-model refactor or a deliberate ignore).
  final GateSeverity severity;

  /// Whether `// crap:ignore` comments may suppress violations of this
  /// gate. Disabled by default — suppression must be opted into.
  final bool ignorable;

  /// Minimum number of assigned lifecycle bool flags before a class is
  /// reported as a boolean-cluster state machine.
  final int minFlags;

  /// Minimum distinct methods mutating a single flag/status field
  /// before that field is reported.
  final int minMutators;

  /// Creates an [ImplicitStateGateConfig].
  const ImplicitStateGateConfig({
    this.enabled = true,
    this.severity = GateSeverity.warning,
    this.ignorable = false,
    this.minFlags = 3,
    this.minMutators = 2,
  });
}
