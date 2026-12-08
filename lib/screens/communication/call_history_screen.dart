import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/voice_call_service.dart';

class CallHistoryScreen extends StatelessWidget {
  const CallHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Call history')),
      body:
          uid == null
              ? const Center(child: Text('Sign in to view call history.'))
              : StreamBuilder<
                List<QueryDocumentSnapshot<Map<String, dynamic>>>
              >(
                stream: VoiceCallService.history(uid),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Could not load call history: ${snapshot.error}',
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final calls = snapshot.data!;
                  if (calls.isEmpty) {
                    return const Center(child: Text('No calls yet.'));
                  }
                  return ListView.separated(
                    itemCount: calls.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final document = calls[index];
                      final call = document.data();
                      final outgoing = call['callerId'] == uid;
                      final name =
                          outgoing
                              ? call['calleeName'] as String? ??
                                  'Blood Connect user'
                              : call['callerName'] as String? ??
                                  'Blood Connect user';
                      final status = call['status'] as String? ?? 'ended';
                      final createdAt = call['createdAt'];
                      final date =
                          createdAt is Timestamp ? createdAt.toDate() : null;
                      final duration =
                          (call['durationSec'] as num?)?.toInt() ?? 0;
                      return ListTile(
                        leading: Icon(
                          status == 'missed' && !outgoing
                              ? Icons.call_missed
                              : outgoing
                              ? Icons.call_made
                              : Icons.call_received,
                          color:
                              status == 'missed' && !outgoing
                                  ? Theme.of(context).colorScheme.error
                                  : null,
                        ),
                        title: Text(name),
                        subtitle: Text(
                          '${outgoing ? 'Outgoing' : 'Incoming'} · $status'
                          '${duration > 0 ? ' · ${_formatDuration(duration)}' : ''}'
                          '${date == null ? '' : ' · ${DateFormat.yMMMd().add_jm().format(date)}'}',
                        ),
                      );
                    },
                  );
                },
              ),
    );
  }

  String _formatDuration(int seconds) {
    final duration = Duration(seconds: seconds);
    final minutes = duration.inMinutes;
    final remainingSeconds = duration.inSeconds.remainder(60);
    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }
}
