import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../l10n/app_localizations.dart';

/// True when none of the reported connections can reach a network.
bool isOfflineResult(List<ConnectivityResult> results) =>
    results.isEmpty || results.every((r) => r == ConnectivityResult.none);

/// Wraps the whole app (MaterialApp.builder) and shows a slim banner at the
/// top while the device has no network connection.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({
    super.key,
    required this.child,
    this.connectivityStream,
  });

  final Widget child;

  /// Test hook; defaults to connectivity_plus.
  final Stream<List<ConnectivityResult>>? connectivityStream;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    final custom = widget.connectivityStream;
    if (custom != null) {
      _sub = custom.listen(_update);
      return;
    }
    try {
      final c = Connectivity();
      c.checkConnectivity().then(_update).catchError((Object _) {});
      _sub = c.onConnectivityChanged.listen(_update, onError: (Object _) {});
    } catch (_) {
      // Plugin unavailable (tests / unsupported platform): never show.
    }
  }

  void _update(List<ConnectivityResult> results) {
    final offline = isOfflineResult(results);
    if (mounted && offline != _offline) setState(() => _offline = offline);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _offline
              ? Material(
                  color: AppColors.textPrimary,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      top: padding.top + 6,
                      bottom: 6,
                      start: 12,
                      end: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const ExcludeSemantics(
                          child: Icon(
                            Icons.cloud_off,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              context.l10n.t('offline.banner'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        Expanded(
          child: _offline
              ? MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: widget.child,
                )
              : widget.child,
        ),
      ],
    );
  }
}
