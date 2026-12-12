import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:music_room/app/theme/coloring.dart';
import 'package:music_room/app/theme/texting.dart';
import 'package:music_room/core/notification/notification.dart';
import 'package:music_room/core/notification/provider.dart';
import 'package:music_room/core/utils/busy_notifier.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/core/utils/logger.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/widgets/google/gsi_button.dart';

class GoogleWebSignIn extends ConsumerStatefulWidget {
  const GoogleWebSignIn({
    super.key,
    required this.onIdToken,
    required this.busyProvider,
    required this.label,
    this.apiErrorKind = NotificationKind.error,
    this.compact = false,
    this.successMessage,
  });

  final Future<void> Function(String idToken) onIdToken;
  final NotifierProvider<BusyNotifier, bool> busyProvider;
  final String label;
  final NotificationKind apiErrorKind;
  final bool compact;
  final String? successMessage;

  @override
  ConsumerState<GoogleWebSignIn> createState() => _GoogleWebSignInState();
}

class _GoogleWebSignInState extends ConsumerState<GoogleWebSignIn> {
  late final Future<void> _ready;
  StreamSubscription<String>? _subscription;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authProvider.notifier);
    _ready = auth.ensureGoogleInitialized();
    _subscription = auth.googleButtonIdTokens.listen(_onIdToken, onError: _onError);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _onIdToken(String idToken) async {
    if (!mounted) return;
    final ok = await ref.read(widget.busyProvider.notifier).run(
      () => widget.onIdToken(idToken),
      label: widget.label,
      apiErrorKind: widget.apiErrorKind,
    );
    final message = widget.successMessage;
    if (ok && message != null && mounted) {
      ref.read(notificationProvider.notifier).success(message);
    }
  }

  void _onError(Object error) {
    if (error is GoogleSignInException && error.code == GoogleSignInExceptionCode.canceled) {
      return;
    }
    logger.error('Google sign-in failed', error: error);
    if (!mounted) return;
    ref.read(notificationProvider.notifier).error(
      widget.label,
      description: 'Google sign-in failed.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.compact ? 32.0 : 40.0;
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final error = snapshot.error;
          return Text(
            error is ApiException ? error.message : 'Google sign-in is unavailable.',
            textAlign: TextAlign.center,
            style: Texting.bodyMedium.copyWith(color: Coloring.secondary),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return SizedBox(
            height: height,
            child: const Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return Center(child: gsiButton(compact: widget.compact));
      },
    );
  }
}
