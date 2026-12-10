import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/database/app_database.dart';

class SpecialProjectModeState {
  final bool isEnabled;
  final String? activeProjectId;
  final bool isLoaded;

  const SpecialProjectModeState({
    this.isEnabled = false,
    this.activeProjectId,
    this.isLoaded = false,
  });

  SpecialProjectModeState copyWith({
    bool? isEnabled,
    String? activeProjectId,
    bool clearProjectId = false,
    bool? isLoaded,
  }) {
    return SpecialProjectModeState(
      isEnabled: isEnabled ?? this.isEnabled,
      activeProjectId: clearProjectId ? null : (activeProjectId ?? this.activeProjectId),
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SpecialProjectModeState &&
            other.isEnabled == isEnabled &&
            other.activeProjectId == activeProjectId &&
            other.isLoaded == isLoaded;
  }

  @override
  int get hashCode => Object.hash(isEnabled, activeProjectId, isLoaded);
}

class SpecialProjectModeNotifier extends StateNotifier<SpecialProjectModeState> {
  static const String keyEnabled = 'special_project_mode_enabled';
  static const String keyProjectId = 'special_project_mode_project_id';

  final Future<SharedPreferences> Function() _prefsLoader;
  late final Future<void> _initFuture;

  SpecialProjectModeNotifier({Future<SharedPreferences> Function()? prefsLoader})
      : _prefsLoader = prefsLoader ?? SharedPreferences.getInstance,
        super(const SpecialProjectModeState()) {
    _initFuture = _load();
  }

  Future<void> ensureLoaded() => _initFuture;

  Future<void> _load() async {
    try {
      final prefs = await _prefsLoader();
      final enabled = prefs.getBool(keyEnabled) ?? false;
      final projectId = prefs.getString(keyProjectId);
      if (mounted) {
        state = SpecialProjectModeState(
          isEnabled: enabled && projectId != null && projectId.isNotEmpty,
          activeProjectId: (projectId != null && projectId.isNotEmpty) ? projectId : null,
          isLoaded: true,
        );
      }
    } catch (_) {
      if (mounted) {
        state = state.copyWith(isLoaded: true);
      }
    }
  }

  Future<void> reload() => _load();

  Future<void> enable(String projectId) async {
    await ensureLoaded();
    final prefs = await _prefsLoader();
    await prefs.setBool(keyEnabled, true);
    await prefs.setString(keyProjectId, projectId);
    if (mounted) {
      state = SpecialProjectModeState(
        isEnabled: true,
        activeProjectId: projectId,
        isLoaded: true,
      );
    }
  }

  Future<void> disable() async {
    await ensureLoaded();
    final prefs = await _prefsLoader();
    await prefs.setBool(keyEnabled, false);
    if (mounted) {
      state = state.copyWith(isEnabled: false, isLoaded: true);
    }
  }

  Future<void> switchProject(String projectId) async {
    await enable(projectId);
  }

  /// Ensures activeProjectId still exists in [activeProjects].
  /// If enabled and the project was deleted or deactivated, turns OFF safely.
  Future<void> validateAgainstActiveProjects(List<Project> activeProjects) async {
    await ensureLoaded();
    if (!state.isEnabled) return;
    final stillActive = state.activeProjectId != null &&
        activeProjects.any((p) => p.id == state.activeProjectId);
    if (!stillActive) {
      await disable();
    }
  }
}

final specialProjectModeProvider =
    StateNotifierProvider<SpecialProjectModeNotifier, SpecialProjectModeState>(
  (ref) => SpecialProjectModeNotifier(),
);
