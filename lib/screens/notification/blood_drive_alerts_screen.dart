import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
import '../../models/notification_model.dart';
import '../../services/firestore_service.dart';
import '../donor/widgets/donor_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Upcoming blood drives (`blood_drives`, read-only for users). Reached from
/// the notifications inbox.
class BloodDriveAlertsScreen extends StatefulWidget {
  const BloodDriveAlertsScreen({super.key});

  @override
  State<BloodDriveAlertsScreen> createState() => _BloodDriveAlertsScreenState();
}

class _BloodDriveAlertsScreenState extends State<BloodDriveAlertsScreen> {
  final _db = FirestoreService();
  late Stream<List<BloodDriveModel>> _stream = _db.getAllBloodDrives();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.t('drives.title'))),
      body: StreamBuilder<List<BloodDriveModel>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ErrorState(
              message: context.l10n.m(friendlyError(snapshot.error)),
              onRetry: () => setState(() => _stream = _db.getAllBloodDrives()),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final now = DateTime.now();
          final drives = snapshot.data!
              .where((d) => d.endDate.isAfter(now))
              .toList();
          if (drives.isEmpty) {
            return EmptyState(
              icon: Icons.event_note,
              title: context.l10n.t('drives.empty'),
              message: context.l10n.t('drives.emptyBody'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: drives.length,
            itemBuilder: (context, i) => _DriveCard(drive: drives[i]),
          );
        },
      ),
    );
  }
}

class _DriveCard extends StatelessWidget {
  const _DriveCard({required this.drive});
  final BloodDriveModel drive;

  Future<void> _launch(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.t('drives.openFailed');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('launch failed');
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final date = DateFormat('EEE, d MMM yyyy', l.localeName);
    final time = DateFormat('h:mm a', l.localeName);
    final target = drive.targetDonations <= 0 ? 1 : drive.targetDonations;
    final progress = (drive.currentDonations / target).clamp(0.0, 1.0);
    final hasCoords = drive.latitude != 0 || drive.longitude != 0;
    final phone = drive.organizerPhone?.trim() ?? '';

    return Card(
      margin: const EdgeInsetsDirectional.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              drive.title.isEmpty ? l.t('drives.fallbackTitle') : drive.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              drive.location.isEmpty
                  ? l.t('drives.locationTba')
                  : drive.location,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            if ((drive.organizerName ?? '').isNotEmpty)
              Text(
                l.t('drives.organisedBy', {'name': drive.organizerName}),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            const Divider(height: 24),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ExcludeSemantics(
                      child: Icon(
                        Icons.calendar_today,
                        size: 16,
                        color: AppColors.primaryRed,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(date.format(drive.startDate)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ExcludeSemantics(
                      child: Icon(
                        Icons.access_time,
                        size: 16,
                        color: AppColors.primaryRed,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${time.format(drive.startDate)} – ${time.format(drive.endDate)}',
                    ),
                  ],
                ),
              ],
            ),
            if (drive.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(drive.description),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: drive.bloodGroupsNeeded
                  .map((g) => StatusChip(label: g, color: AppColors.primaryRed))
                  .toList(),
            ),
            const SizedBox(height: 12),
            Text(
              l.t('drives.progress', {
                'current': drive.currentDonations,
                'target': drive.targetDonations,
              }),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
              color: AppColors.primaryRed,
            ),
            if (hasCoords || phone.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (hasCoords)
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.directions, size: 18),
                        label: Text(l.t('drives.directions')),
                        onPressed: () => _launch(
                          context,
                          Uri.parse(
                            'https://www.google.com/maps/search/?api=1&query=${drive.latitude},${drive.longitude}',
                          ),
                        ),
                      ),
                    ),
                  if (hasCoords && phone.isNotEmpty) const SizedBox(width: 8),
                  if (phone.isNotEmpty)
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.call, size: 18),
                        label: Text(l.t('drives.callOrganiser')),
                        onPressed: () =>
                            _launch(context, Uri(scheme: 'tel', path: phone)),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
