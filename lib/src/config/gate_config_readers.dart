part of 'config_loader.dart';

/// YAML keys shared by the per-gate config readers.
const String _maxLinesKey = 'max_lines';
const String _entriesKey = 'entries';
const String _dirsKey = 'dirs';

/// The per-pattern `config` key of folder_structure.
const String _maxParamsKey = 'max_params';
const String _maxComplexityKey = 'max_complexity';
const String _minLengthKey = 'min_length';
const String _isAggregatePartsKey = 'is_aggregate_parts';
const String _locEntriesCtx = '$kGatePrefix.${GateIds.loc}.entries';
const String _complexityEntriesCtx =
    '$kGatePrefix.${GateIds.complexity}.entries';

/// Reads the per-gate sub-configs under the `gates` key; each reader
/// validates its gate's keys and applies per-key defaults from [base].
class _GateConfigReaders {
  static LocGateConfig readLoc(Object? node, LocGateConfig base, String path) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.loc}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        _maxLinesKey,
        _entriesKey,
        _isAggregatePartsKey,
        kExclude
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return LocGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          maxLines: _ConfigScalars.readInt(
              map, _maxLinesKey, base.maxLines, path, ctx),
          entries: readLocEntries(map[_entriesKey], path),
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
          isAggregateParts: _ConfigScalars.readBool(
              map, _isAggregatePartsKey, base.isAggregateParts, path, ctx),
        );
      },
    );
  }

  static List<LocPathEntry> readLocEntries(Object? node, String path) {
    if (node == null) return const [];
    return _ConfigScalars.entryMaps(node, _locEntriesCtx, path)
        .map((entry) => LocPathEntry(
              maxLines: _ConfigScalars.requiredInt(
                  entry, _maxLinesKey, _locEntriesCtx, path),
              paths: _ConfigScalars.entryPaths(entry, _locEntriesCtx, path),
            ))
        .toList();
  }

  static TestCoverageGateConfig readTestCoverage(
    Object? node,
    TestCoverageGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.testCoverage}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        'min_percent',
        'per_file',
        _dirsKey
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return TestCoverageGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          minPercent: _ConfigScalars.readNum(
              map, 'min_percent', base.minPercent, path, ctx),
          perFile:
              _ConfigScalars.readBool(map, 'per_file', base.perFile, path, ctx),
          dirs: _ConfigScalars.strList(map, _dirsKey, base.dirs, path, ctx),
        );
      },
    );
  }

  static GoldenGateConfig readGolden(
    Object? node,
    GoldenGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.golden}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        'min_widget_coverage',
        'widget_dirs',
        'test_dirs',
        'exclude_widgets',
        'require_viewport_matrix',
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return GoldenGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          minWidgetCoverage: _ConfigScalars.readNum(
              map, 'min_widget_coverage', base.minWidgetCoverage, path, ctx),
          widgetDirs: _ConfigScalars.strList(
              map, 'widget_dirs', base.widgetDirs, path, ctx),
          testDirs: _ConfigScalars.strList(
              map, 'test_dirs', base.testDirs, path, ctx),
          excludeWidgets: _ConfigScalars.strList(
              map, 'exclude_widgets', base.excludeWidgets, path, ctx),
          requireViewportMatrix: _ConfigScalars.readBool(map,
              'require_viewport_matrix', base.requireViewportMatrix, path, ctx),
        );
      },
    );
  }

  static HardcodedStringsGateConfig readHardcodedStrings(
    Object? node,
    HardcodedStringsGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.hardcodedStrings}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        'ignore_marker',
        'check_params'
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return HardcodedStringsGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          ignoreMarker: _ConfigScalars.str(
              map, 'ignore_marker', base.ignoreMarker, path, ctx),
          checkParams: _ConfigScalars.strList(
              map, 'check_params', base.checkParams, path, ctx),
        );
      },
    );
  }

  static StringHazardsGateConfig readStringHazards(
    Object? node,
    StringHazardsGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.stringHazards}',
      const {_enabledKey, _severityKey, _ignorableKey},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return StringHazardsGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
        );
      },
    );
  }

  static AccessibilityGateConfig readAccessibility(
    Object? node,
    AccessibilityGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.accessibility}',
      const {_enabledKey, _severityKey, _ignorableKey, 'require_label_for'},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return AccessibilityGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          requireLabelFor: _ConfigScalars.strList(
              map, 'require_label_for', base.requireLabelFor, path, ctx),
        );
      },
    );
  }

  static ComplexityGateConfig readComplexity(
    Object? node,
    ComplexityGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.complexity}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        _maxComplexityKey,
        _entriesKey,
        'count_lambdas',
        'metric'
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return ComplexityGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          maxComplexity: _ConfigScalars.readInt(
              map, _maxComplexityKey, base.maxComplexity, path, ctx),
          entries: readComplexityEntries(map[_entriesKey], path),
          countLambdas: _ConfigScalars.readBool(
              map, 'count_lambdas', base.countLambdas, path, ctx),
          metric: _ConfigScalars.complexityMetric(
              map, 'metric', base.metric, path, ctx),
        );
      },
    );
  }

  static List<ComplexityPathEntry> readComplexityEntries(
    Object? node,
    String path,
  ) {
    if (node == null) return const [];
    return _ConfigScalars.entryMaps(node, _complexityEntriesCtx, path)
        .map((entry) => ComplexityPathEntry(
              maxComplexity: _ConfigScalars.requiredInt(
                  entry, _maxComplexityKey, _complexityEntriesCtx, path),
              paths:
                  _ConfigScalars.entryPaths(entry, _complexityEntriesCtx, path),
            ))
        .toList();
  }

  static MethodSizeGateConfig readMethodSize(
    Object? node,
    MethodSizeGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.methodSize}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        _maxLinesKey,
        _maxParamsKey,
        _entriesKey
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return MethodSizeGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          maxLines: _ConfigScalars.readInt(
              map, _maxLinesKey, base.maxLines, path, ctx),
          maxParams: _ConfigScalars.readInt(
              map, _maxParamsKey, base.maxParams, path, ctx),
          entries: readMethodSizeEntries(map[_entriesKey], path),
        );
      },
    );
  }

  static List<MethodSizePathEntry> readMethodSizeEntries(
    Object? node,
    String path,
  ) {
    if (node == null) return const [];
    const ctx = '$kGatePrefix.${GateIds.methodSize}.entries';
    return _ConfigScalars.entryMaps(node, ctx, path).map((entry) {
      _ConfigScalars.checkKeys(
          entry, const {_maxLinesKey, _maxParamsKey, 'paths'}, path, ctx);
      final maxLines =
          _ConfigScalars.optionalInt(entry, _maxLinesKey, ctx, path);
      final maxParams =
          _ConfigScalars.optionalInt(entry, _maxParamsKey, ctx, path);
      if (maxLines == null && maxParams == null) {
        throw ConfigException(
          path,
          ctx,
          'entry must set at least one of max_lines, max_params',
        );
      }
      return MethodSizePathEntry(
        maxLines: maxLines,
        maxParams: maxParams,
        paths: _ConfigScalars.entryPaths(entry, ctx, path),
      );
    }).toList();
  }

  static NestingGateConfig readNesting(
    Object? node,
    NestingGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.nesting}',
      const {_enabledKey, _severityKey, _ignorableKey, 'max_nesting'},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return NestingGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          maxNesting: _ConfigScalars.readInt(
              map, 'max_nesting', base.maxNesting, path, ctx),
        );
      },
    );
  }

  static ClassSizeGateConfig readClassSize(
    Object? node,
    ClassSizeGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.classSize}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        'max_methods',
        'max_wmc'
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return ClassSizeGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          maxMethods: _ConfigScalars.readInt(
              map, 'max_methods', base.maxMethods, path, ctx),
          maxWmc:
              _ConfigScalars.readInt(map, 'max_wmc', base.maxWmc, path, ctx),
        );
      },
    );
  }

  static WeightOfClassGateConfig readWeightOfClass(
    Object? node,
    WeightOfClassGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.weightOfClass}',
      const {_enabledKey, _severityKey, _ignorableKey, 'max_weight', kExclude},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return WeightOfClassGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          maxWeight: _ConfigScalars.readNum(
              map, 'max_weight', base.maxWeight, path, ctx),
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
        );
      },
    );
  }

  static UnusedCodeGateConfig readUnusedCode(
    Object? node,
    UnusedCodeGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.unusedCode}',
      const {_enabledKey, _severityKey, _ignorableKey, kExclude},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return UnusedCodeGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
        );
      },
    );
  }

  static UnusedFilesGateConfig readUnusedFiles(
    Object? node,
    UnusedFilesGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.unusedFiles}',
      const {_enabledKey, _severityKey, _ignorableKey, _dirsKey, kExclude},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return UnusedFilesGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          dirs: _ConfigScalars.strList(map, _dirsKey, base.dirs, path, ctx),
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
        );
      },
    );
  }

  static BannedImportsGateConfig readBannedImports(
    Object? node,
    BannedImportsGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.bannedImports}',
      const {_enabledKey, _severityKey, _ignorableKey, 'rules'},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return BannedImportsGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          rules: readBannedImportRules(map['rules'], path),
        );
      },
    );
  }

  static List<BannedImportRule> readBannedImportRules(
    Object? node,
    String path,
  ) {
    if (node == null) return const [];
    if (node is! YamlList) {
      throw ConfigException(
        path,
        '$kGatePrefix.${GateIds.bannedImports}.rules',
        'expected a list of rules',
      );
    }
    const ctx = '$kGatePrefix.${GateIds.bannedImports}.rules';
    return [
      for (final n in node.nodes) _readBannedImportRule(n, path, ctx),
    ];
  }

  /// Parses one `gates.banned_imports.rules` entry.
  static BannedImportRule _readBannedImportRule(
    Object? node,
    String path,
    String ctx,
  ) {
    if (node is! YamlMap) {
      throw ConfigException(path, ctx, 'expected rule maps');
    }
    _ConfigScalars.checkKeys(
        node, const {'from', 'forbid', 'message'}, path, ctx);
    final forbid = _ConfigScalars.strList(node, 'forbid', const [], path, ctx);
    if (forbid.isEmpty) {
      throw ConfigException(
        path,
        '$ctx.forbid',
        'expected a non-empty list of globs',
      );
    }
    return BannedImportRule(
      from: _requiredGlob(node['from'], path, ctx),
      forbid: forbid,
      message: _optionalString(node['message'], '$ctx.message', path),
    );
  }

  /// A required non-empty glob string under [ctx].from.
  static String _requiredGlob(Object? value, String path, String ctx) {
    if (value is! String || value.isEmpty) {
      throw ConfigException(path, '$ctx.from', 'expected a non-empty glob');
    }
    return value;
  }

  /// An optional string value at [key], when not `null`.
  static String? _optionalString(Object? value, String key, String path) {
    if (value != null && value is! String) {
      throw ConfigException(path, key, _expectedStringMsg);
    }
    return value as String?;
  }

  static PublicDocsGateConfig readPublicDocs(
    Object? node,
    PublicDocsGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.publicDocs}',
      const {_enabledKey, _severityKey, _ignorableKey, kExclude},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return PublicDocsGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
        );
      },
    );
  }

  static DuplicationGateConfig readDuplication(
    Object? node,
    DuplicationGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.duplication}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        kThreshold,
        'report',
        'min_tokens',
        'min_lines',
        'ignore_locals',
        'ignore_literals',
        'ignore_identifiers',
        'ignore_imports',
        'ignore_gaps',
        'skip_duplicate_files',
        kExclude,
        _sourcesKey
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return DuplicationGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          threshold: _ConfigScalars.readNum(
              map, kThreshold, base.threshold, path, ctx),
          report: _ConfigScalars.duplicationReport(
              map, 'report', base.report, path, ctx),
          matching: DuplicationMatching(
            minTokens: _ConfigScalars.readInt(
                map, 'min_tokens', base.matching.minTokens, path, ctx),
            minLines: _ConfigScalars.readInt(
                map, 'min_lines', base.matching.minLines, path, ctx),
            ignoreLocals: _ConfigScalars.readBool(
                map, 'ignore_locals', base.matching.ignoreLocals, path, ctx),
            ignoreLiterals: _ConfigScalars.readBool(map, 'ignore_literals',
                base.matching.ignoreLiterals, path, ctx),
            ignoreIdentifiers: _ConfigScalars.readBool(
                map,
                'ignore_identifiers',
                base.matching.ignoreIdentifiers,
                path,
                ctx),
            ignoreImports: _ConfigScalars.readBool(
                map, 'ignore_imports', base.matching.ignoreImports, path, ctx),
            ignoreGaps: _ConfigScalars.readInt(
                map, 'ignore_gaps', base.matching.ignoreGaps, path, ctx),
            skipDuplicateFiles: _ConfigScalars.readBool(
                map,
                'skip_duplicate_files',
                base.matching.skipDuplicateFiles,
                path,
                ctx),
          ),
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
          sources:
              _ConfigScalars.strList(map, _sourcesKey, base.sources, path, ctx),
        );
      },
    );
  }

  static FileNamingGateConfig readFileNaming(
    Object? node,
    FileNamingGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.fileNaming}',
      const {_enabledKey, _severityKey, _ignorableKey, kExclude, 'allow'},
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return FileNamingGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
          allow: _ConfigScalars.strList(map, 'allow', base.allow, path, ctx),
        );
      },
    );
  }

  static MagicConstantsGateConfig readMagicConstants(
    Object? node,
    MagicConstantsGateConfig base,
    String path,
  ) {
    return _ConfigScalars.readGateConfig(
      node,
      base,
      path,
      '$kGatePrefix.${GateIds.magicConstants}',
      const {
        _enabledKey,
        _severityKey,
        _ignorableKey,
        'flag_hex_colors',
        'min_duplicates',
        _minLengthKey,
        kExclude,
      },
      (map, base, path, ctx) {
        final flags = _ConfigScalars.gateFlags(map, base, path, ctx);
        return MagicConstantsGateConfig(
          enabled: flags.enabled,
          severity: flags.severity,
          ignorable: flags.ignorable,
          flagHexColors: _ConfigScalars.readBool(
              map, 'flag_hex_colors', base.flagHexColors, path, ctx),
          minDuplicates: _ConfigScalars.readInt(
              map, 'min_duplicates', base.minDuplicates, path, ctx),
          minLength: _ConfigScalars.readInt(
              map, _minLengthKey, base.minLength, path, ctx),
          exclude:
              _ConfigScalars.strList(map, kExclude, base.exclude, path, ctx),
        );
      },
    );
  }
}
