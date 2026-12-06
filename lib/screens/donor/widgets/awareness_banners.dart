import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';
import '../../../services/admin_service.dart';
import '../../admin/admin_logic.dart';

/// Admin-created awareness banners (English/Urdu) on the donor home screen.
/// Shows live banners by priority; views and clicks are counted server-side
/// (recordBannerEvent, once per user per day). Renders nothing when empty.
class AwarenessBanners extends StatefulWidget {
  const AwarenessBanners({super.key, this.stream, this.onEvent});

  /// Test seam: banner docs (with `id`). Defaults to Firestore.
  final Stream<List<Map<String, dynamic>>>? stream;

  /// Test seam: (bannerId, 'view' | 'click'). Defaults to AdminService.
  final void Function(String bannerId, String event)? onEvent;

  @override
  State<AwarenessBanners> createState() => _AwarenessBannersState();
}

class _AwarenessBannersState extends State<AwarenessBanners> {
  /// Views already reported in this app session.
  static final Set<String> _viewed = {};
  late final Stream<List<Map<String, dynamic>>> _stream = widget.stream ??
      FirebaseFirestore.instance
          .collection('awareness_banners')
          .where('active', isEqualTo: true)
          .limit(20)
          .snapshots()
          .map((s) => s.docs.map((d) => {...d.data(), 'id': d.id}).toList());
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _event(String id, String event) {
    if (event == 'view' && !_viewed.add(id)) return;
    final cb = widget.onEvent;
    if (cb != null) return cb(id, event);
    unawaited(AdminService().recordBannerEvent(id, event).catchError((_) {}));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        final banners = liveBanners(snap.data ?? const [], DateTime.now());
        if (banners.isEmpty) return const SizedBox.shrink();
        final urdu = Localizations.localeOf(context).languageCode == 'ur';
        final i = _index.clamp(0, banners.length - 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _event('${banners[i]['id']}', 'view');
        });
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            children: [
              SizedBox(
                // Grows with the text scale so title + body never clip.
                height: MediaQuery.textScalerOf(context).scale(128).clamp(128.0, 260.0),
                child: PageView.builder(
                  controller: _page,
                  itemCount: banners.length,
                  onPageChanged: (p) => setState(() => _index = p),
                  itemBuilder: (context, p) => _BannerCard(
                    banner: banners[p],
                    urdu: urdu,
                    onTap: () => _open(banners[p], urdu),
                  ),
                ),
              ),
              if (banners.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var d = 0; d < banners.length; d++)
                        ExcludeSemantics(child: Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: d == i ? AppColors.primaryRed : Colors.grey.shade400,
                          ),
                        )),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _open(Map<String, dynamic> b, bool urdu) {
    _event('${b['id']}', 'click');
    final img = (b['imageUrl'] ?? '').toString();
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(localized(b, 'title', urdu: urdu)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (img.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Image.network(img, height: 160, fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
            Text(localized(b, 'body', urdu: urdu)),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(MaterialLocalizations.of(c).closeButtonLabel),
          ),
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.banner, required this.urdu, required this.onTap});
  final Map<String, dynamic> banner;
  final bool urdu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final img = (banner['imageUrl'] ?? '').toString();
    // Read as one button: title + body.
    return MergeSemantics(child: Semantics(button: true, child: Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      color: AppColors.primaryRed.withValues(alpha: 0.08),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (img.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(img, width: 88, height: 88, fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => const Icon(Icons.campaign, size: 40, color: AppColors.primaryRed)),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 12),
                  child: Icon(Icons.campaign, size: 40, color: AppColors.primaryRed),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(localized(banner, 'title', urdu: urdu),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text(localized(banner, 'body', urdu: urdu), maxLines: 3, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    )));
  }
}
