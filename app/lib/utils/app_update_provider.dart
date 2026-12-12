import 'dart:async';

import 'package:anitrack/utils/app_update_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

enum AppUpdatePhase {
  idle,
  checking,
  available,
  downloading,
  installing,
  upToDate,
  error,
}

class AppUpdateState {
  const AppUpdateState({
    this.phase = AppUpdatePhase.idle,
    this.update,
    this.progress = 0,
    this.message,
    this.manual = false,
  });

  final AppUpdatePhase phase;
  final AppUpdateInfo? update;
  final double progress;
  final String? message;
  final bool manual;

  AppUpdateState copyWith({
    AppUpdatePhase? phase,
    AppUpdateInfo? update,
    double? progress,
    String? message,
    bool? manual,
    bool clearUpdate = false,
    bool clearMessage = false,
  }) {
    return AppUpdateState(
      phase: phase ?? this.phase,
      update: clearUpdate ? null : (update ?? this.update),
      progress: progress ?? this.progress,
      message: clearMessage ? null : (message ?? this.message),
      manual: manual ?? this.manual,
    );
  }
}

class AppUpdateController extends Notifier<AppUpdateState> {
  late final AppUpdateService _service;
  bool _dialogVisible = false;

  @override
  AppUpdateState build() {
    _service = AppUpdateService();
    ref.keepAlive();

    if (_service.isSupported) {
      Future<void>.delayed(const Duration(seconds: 4), () {
        unawaited(checkForUpdates(manual: false));
      });
    }

    return const AppUpdateState();
  }

  Future<void> checkForUpdates({required bool manual}) async {
    if (!_service.isSupported) {
      if (manual) {
        state = state.copyWith(
          phase: AppUpdatePhase.error,
          manual: true,
          message: 'In-app updates are only available on Android.',
        );
      }
      return;
    }

    if (!manual && state.phase == AppUpdatePhase.checking) return;
    if (!manual &&
        (state.phase == AppUpdatePhase.downloading ||
            state.phase == AppUpdatePhase.installing)) {
      return;
    }

    if (!manual) {
      final shouldCheck = await _service.shouldAutoCheck();
      if (!shouldCheck) return;
    }

    state = state.copyWith(
      phase: AppUpdatePhase.checking,
      manual: manual,
      clearMessage: true,
      progress: 0,
    );

    try {
      final update = await _service.checkForUpdate(ignoreSkipped: manual);
      if (update == null) {
        state = state.copyWith(
          phase: AppUpdatePhase.upToDate,
          manual: manual,
          clearUpdate: true,
          message: manual ? 'You are on the latest version.' : null,
        );
        return;
      }

      state = state.copyWith(
        phase: AppUpdatePhase.available,
        update: update,
        manual: manual,
        clearMessage: true,
      );
    } catch (e) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        manual: manual,
        message: e.toString(),
      );
    }
  }

  Future<void> downloadAndInstall() async {
    final update = state.update;
    if (update == null) return;

    state = state.copyWith(
      phase: AppUpdatePhase.downloading,
      progress: 0,
      clearMessage: true,
    );

    try {
      final file = await _service.downloadApk(
        update,
        onProgress: (value) {
          state = state.copyWith(
            phase: AppUpdatePhase.downloading,
            progress: value,
          );
        },
      );

      state = state.copyWith(
        phase: AppUpdatePhase.installing,
        progress: 1,
      );
      await _service.installApk(file);
      state = state.copyWith(
        phase: AppUpdatePhase.idle,
        clearUpdate: true,
        clearMessage: true,
      );
    } catch (e) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        message: e.toString(),
      );
      rethrow;
    }
  }

  Future<void> skipCurrent() async {
    final update = state.update;
    if (update != null) {
      await _service.skipVersion(update.version);
    }
    state = state.copyWith(
      phase: AppUpdatePhase.idle,
      clearUpdate: true,
      clearMessage: true,
    );
  }

  void dismissPrompt() {
    state = state.copyWith(
      phase: AppUpdatePhase.idle,
      clearUpdate: true,
      clearMessage: true,
    );
  }

  Future<void> openReleasePage() async {
    final url = state.update?.htmlUrl;
    if (url == null) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  bool get dialogVisible => _dialogVisible;

  void setDialogVisible(bool visible) {
    _dialogVisible = visible;
  }
}

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(
  AppUpdateController.new,
);

class AppUpdateListener extends ConsumerStatefulWidget {
  const AppUpdateListener({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppUpdateListener> createState() => _AppUpdateListenerState();
}

class _AppUpdateListenerState extends ConsumerState<AppUpdateListener> {
  @override
  Widget build(BuildContext context) {
    ref.listen<AppUpdateState>(appUpdateControllerProvider, (previous, next) {
      final controller = ref.read(appUpdateControllerProvider.notifier);

      final becameAvailable = next.phase == AppUpdatePhase.available &&
          previous?.phase != AppUpdatePhase.available;
      final manualFeedback = next.manual &&
          (next.phase == AppUpdatePhase.upToDate ||
              next.phase == AppUpdatePhase.error) &&
          previous?.phase == AppUpdatePhase.checking;

      if (becameAvailable && next.update != null && !controller.dialogVisible) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(_showUpdateDialog(context, next.update!));
        });
      }

      if (manualFeedback && next.message != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(next.message!)),
          );
        });
      }
    });

    return widget.child;
  }

  Future<void> _showUpdateDialog(
    BuildContext context,
    AppUpdateInfo update,
  ) async {
    final controller = ref.read(appUpdateControllerProvider.notifier);
    if (controller.dialogVisible) return;
    controller.setDialogVisible(true);

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return Consumer(
            builder: (context, ref, _) {
              final state = ref.watch(appUpdateControllerProvider);
              final downloading =
                  state.phase == AppUpdatePhase.downloading;
              final installing = state.phase == AppUpdatePhase.installing;
              final busy = downloading || installing;

              return AlertDialog(
                title: Text('Update ${update.tagName}'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'A new Anitrack release is available from GitHub.',
                    ),
                    if (update.releaseNotes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 160),
                        child: SingleChildScrollView(
                          child: Text(
                            update.releaseNotes,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                    ],
                    if (busy) ...[
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: downloading ? state.progress : null,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        installing
                            ? 'Opening installer…'
                            : 'Downloading ${(state.progress * 100).clamp(0, 100).toStringAsFixed(0)}%',
                      ),
                    ],
                    if (state.phase == AppUpdatePhase.error &&
                        state.message != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        state.message!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
                actions: [
                  if (!busy)
                    TextButton(
                      onPressed: () async {
                        await controller.skipCurrent();
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      },
                      child: const Text('Later'),
                    ),
                  if (!busy)
                    TextButton(
                      onPressed: () => controller.openReleasePage(),
                      child: const Text('GitHub'),
                    ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            try {
                              await controller.downloadAndInstall();
                              if (dialogContext.mounted) {
                                Navigator.of(dialogContext).pop();
                              }
                            } catch (_) {
                              // Error text is shown inside the dialog.
                            }
                          },
                    child: Text(
                      state.phase == AppUpdatePhase.error
                          ? 'Retry'
                          : 'Update',
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      controller.setDialogVisible(false);
    }
  }
}
