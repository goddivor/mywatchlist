import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';

/// Loads one AniList home section: what [peek] already holds shows at once (a kept answer,
/// coming back to the home or scrolling back to the section); otherwise [loading] until
/// [load] answers, a "Try again" card when it fails and [builder] with the data. A new
/// [refresh] value reloads with `force` and keeps the old data on screen until the new answer
/// comes; a new [cacheKey] starts over.
class AnilistHomeAsync<T extends Object> extends StatefulWidget {
  final String cacheKey;
  final int refresh;
  final T? Function()? peek;
  final Future<T> Function(bool force) load;
  final Widget loading;
  final Widget Function(BuildContext context, T data) builder;

  const AnilistHomeAsync({
    super.key,
    required this.cacheKey,
    required this.load,
    required this.loading,
    required this.builder,
    this.peek,
    this.refresh = 0,
  });

  @override
  State<AnilistHomeAsync<T>> createState() => _AnilistHomeAsyncState<T>();
}

class _AnilistHomeAsyncState<T extends Object> extends State<AnilistHomeAsync<T>> {
  T? _data;
  bool _failed = false;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _start(force: false);
  }

  @override
  void didUpdateWidget(covariant AnilistHomeAsync<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cacheKey != widget.cacheKey) {
      _data = null;
      _failed = false;
      _start(force: false);
    } else if (oldWidget.refresh != widget.refresh) {
      _start(force: true);
    }
  }

  Future<void> _start({required bool force}) async {
    // A load still running is for an older key or request: its answer must not land here.
    final token = ++_token;
    if (!force) {
      T? kept;
      try {
        kept = widget.peek?.call();
      } catch (_) {}
      if (kept != null) {
        _data = kept;
        _failed = false;
        return;
      }
    }
    if (_failed && mounted) setState(() => _failed = false);
    try {
      final data = await widget.load(force);
      if (!mounted || token != _token) return;
      setState(() {
        _data = data;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || token != _token) return;
      setState(() => _failed = _data == null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data != null) return widget.builder(context, data);
    if (_failed) {
      return AnilistHomeMessage(
        icon: Icons.cloud_off_outlined,
        text: S.current.Hw_Section_Failed,
        actionLabel: S.current.Hw_Retry,
        onAction: () => _start(force: true),
      );
    }
    return widget.loading;
  }
}

/// A compact state card of a home section (empty, failed) with an optional action, drawn like
/// MyAnimeList's home.
class AnilistHomeMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const AnilistHomeMessage({super.key, required this.icon, required this.text, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Icon(icon, size: 40, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
