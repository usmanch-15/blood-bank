import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import 'premium_states.dart';

/// Cursor paging retains earlier pages; refresh deliberately starts a new snapshot.
class PagedRecords extends StatefulWidget {
  final Query<Map<String, dynamic>> query;
  final Widget Function(
    BuildContext,
    QueryDocumentSnapshot<Map<String, dynamic>>,
  )
  itemBuilder;
  final String emptyMessage;
  final bool shrinkWrap;
  final int pageSize;
  final IconData emptyIcon;
  const PagedRecords({
    super.key,
    required this.query,
    required this.itemBuilder,
    this.emptyMessage = 'No records yet.',
    this.shrinkWrap = false,
    this.pageSize = 30,
    this.emptyIcon = Icons.inbox_outlined,
  });
  @override
  State<PagedRecords> createState() => _PagedRecordsState();
}

class _PagedRecordsState extends State<PagedRecords> {
  final _items = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  bool _loading = false, _more = true;
  String? _error;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading && !refresh) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      if (refresh) {
        _items.clear();
        _more = true;
      }
    });
    try {
      var query = widget.query.limit(widget.pageSize);
      if (_items.isNotEmpty) query = query.startAfterDocument(_items.last);
      final page = await query.get();
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(page.docs);
        _more = page.docs.length == widget.pageSize;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = AppLocalizations.of(context).unableToLoadRecords,
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () => _load(refresh: true),
    child: NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (!widget.shrinkWrap &&
            notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - 240 &&
            !_loading &&
            _more &&
            _error == null) {
          _load();
        }
        return false;
      },
      child: ListView(
        shrinkWrap: widget.shrinkWrap,
        physics:
            widget.shrinkWrap
                ? const NeverScrollableScrollPhysics()
                : const AlwaysScrollableScrollPhysics(),
        children: [
          if (!widget.shrinkWrap)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: _loading ? null : () => _load(refresh: true),
                icon: const Icon(Icons.refresh),
                label: Text(AppLocalizations.of(context).refresh),
              ),
            ),
          ..._items.map((d) => widget.itemBuilder(context, d)),
          if (_items.isEmpty && !_loading && _error == null)
            PremiumEmptyState(icon: widget.emptyIcon, title: widget.emptyMessage),
          if (_error != null)
            PremiumErrorState(onRetry: _load, message: _error),
          if (_loading) const PremiumLoading(rows: 2),
          if (!_loading && (_more || _error != null))
            TextButton(
              onPressed: _load,
              child: Text(
                _error != null
                    ? AppLocalizations.of(context).retry
                    : AppLocalizations.of(context).loadMore,
              ),
            ),
        ],
      ),
    ),
  );
}
