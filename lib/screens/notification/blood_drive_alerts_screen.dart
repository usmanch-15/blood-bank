import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
import '../../models/notification_model.dart';
import '../../services/firestore_service.dart';
import '../donor/widgets/donor_widgets.dart';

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
      appBar: AppBar(title: const Text('Blood Drives')),
      body: StreamBuilder<List<BloodDriveModel>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ErrorState(
              message: friendlyError(snapshot.error),
              onRetry: () => setState(() => _stream = _db.getAllBloodDrives()),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final now = DateTime.now();
          final drives =
              snapshot.data!.where((d) => d.endDate.isAfter(now)).toList();
          if (drives.isEmpty) {
            return const EmptyState(
              icon: Icons.event_note,
              title: 'No blood drives scheduled',
              message: 'Check back later for upcoming drives.',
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
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('launch failed');
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not open that on this device.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('EEE, d MMM yyyy');
    final time = DateFormat('h:mm a');
    final target = drive.targetDonations <= 0 ? 1 : drive.targetDonations;
    final progress = (drive.currentDonations / target).clamp(0.0, 1.0);
    final hasCoords = drive.latitude != 0 || drive.longitude != 0;
    final phone = drive.organizerPhone?.trim() ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(drive.title.isEmpty ? 'Blood drive' : drive.title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
                drive.location.isEmpty
                    ? 'Location to be announced'
                    : drive.location,
                style: const TextStyle(color: AppColors.textSecondary)),
            if ((drive.organizerName ?? '').isNotEmpty)
              Text('Organised by ${drive.organizerName}',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
            const Divider(height: 24),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.calendar_today,
                      size: 16, color: AppColors.primaryRed),
                  const SizedBox(width: 6),
                  Text(date.format(drive.startDate)),
                ]),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.access_time,
                      size: 16, color: AppColors.primaryRed),
                  const SizedBox(width: 6),
                  Text(
                      '${time.format(drive.startDate)} – ${time.format(drive.endDate)}'),
                ]),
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
                '${drive.currentDonations} of ${drive.targetDonations} donations',
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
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
                        label: const Text('Directions'),
                        onPressed: () => _launch(
                          context,
                          Uri.parse(
                              'https://www.google.com/maps/search/?api=1&query=${drive.latitude},${drive.longitude}'),
                        ),
                      ),
                    ),
                  if (hasCoords && phone.isNotEmpty) const SizedBox(width: 8),
                  if (phone.isNotEmpty)
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.call, size: 18),
                        label: const Text('Call organiser'),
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
