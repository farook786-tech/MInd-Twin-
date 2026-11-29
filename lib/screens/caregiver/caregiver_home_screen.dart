import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../services/caregiver_service.dart';
import '../../services/emergency_contacts.dart';
import '../../services/medication_service.dart';

/// Consent-gated Caregiver / Family Companion Dashboard.
///
/// Streams only what the patient explicitly enabled: crisis alerts,
/// overall wellness summary (never private journals/AI chats), and
/// medication adherence.
class CaregiverHomeScreen extends StatelessWidget {
  const CaregiverHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? '';

    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Family / Caregiver Companion'),
      ),
      body: email.isEmpty
          ? Center(
              child: Text(
                'Sign in with the email your loved one invited.',
                style: TextStyle(color: AppColors.ink70),
              ),
            )
          : StreamBuilder<List<CaregiverLink>>(
              stream: CaregiverService.instance.streamLinksForCaregiverEmail(email),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}', style: TextStyle(color: AppTheme.riskRed)));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final links = snap.data!;
                if (links.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No caregiver invites found for $email.\n\n'
                        'Ask the patient to invite you under Privacy & Consent -> Family / Caregiver Access.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.ink70),
                      ),
                    ),
                  );
                }

                // Prefer the deterministic active doc (<patientId>_<uid>) if present.
                final activeLinks = links.where((l) => l.status == 'active' && l.caregiverUid == user?.uid).toList();
                final pendingLinks = links.where((l) => l.status == 'pending').toList();

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ...pendingLinks.map((p) => AppCard(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Invitation from ${p.patientName}',
                                style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Accept to view consented safety alerts and wellness status.',
                                style: TextStyle(color: AppColors.ink70, fontSize: 13),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.safeGreen),
                                  onPressed: () => CaregiverService.instance.acceptPendingInvite(p),
                                  icon: const Icon(Icons.check_circle_outline),
                                  label: const Text('Accept Caregiver Access'),
                                ),
                              ),
                            ],
                          ),
                        )),
                    ...activeLinks.map((link) => _CaregiverPatientCard(link: link)),
                  ],
                );
              },
            ),
    );
  }
}

class _CaregiverPatientCard extends StatelessWidget {
  final CaregiverLink link;
  const _CaregiverPatientCard({required this.link});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          margin: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppTheme.primaryIndigo.withValues(alpha: 0.25),
                    child: Icon(Icons.favorite_rounded, color: AppTheme.accentCyan),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(link.patientName,
                            style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 17)),
                        Text('Consent-gated companion view',
                            style: TextStyle(color: AppColors.ink60, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => EmergencyContacts.call('14416'),
                      icon: const Icon(Icons.support_agent, size: 18),
                      label: const Text('Tele-MANAS 14416'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.riskRed),
                      onPressed: () => EmergencyContacts.call('112'),
                      icon: const Icon(Icons.local_hospital, size: 18),
                      label: const Text('Emergency 112'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (link.consent.shareWellnessStatus)
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: db.collection('users').doc(link.patientId).snapshots(),
            builder: (context, snap) {
              final d = snap.data?.data() ?? const <String, dynamic>{};
              final risk = (d['riskLevel'] ?? 'stable').toString();
              final hr = (d['latestVitals'] as Map?)?['heartRate']?['value'];
              return AppCard(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Wellness Summary',
                        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    Text('Current status: ${risk.toUpperCase()}', style: TextStyle(color: AppColors.ink70)),
                    if (hr != null) Text('Latest heart rate: $hr bpm', style: TextStyle(color: AppColors.ink70)),
                  ],
                ),
              );
            },
          ),
        if (link.consent.shareCrisisAlerts)
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db
                .collection('crisis_events')
                .where('patientId', isEqualTo: link.patientId)
                .orderBy('timestamp', descending: true)
                .limit(5)
                .snapshots(),
            builder: (context, snap) {
              final docs = snap.data?.docs ?? const [];
              return AppCard(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Recent Safety Alerts',
                        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    if (docs.isEmpty)
                      Text('No safety alerts.', style: TextStyle(color: AppColors.ink70))
                    else
                      ...docs.map((doc) {
                        final data = doc.data();
                        final ack = data['acknowledged'] == true;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.warning_amber_rounded,
                            color: ack ? AppTheme.safeGreen : AppTheme.riskRed,
                          ),
                          title: Text((data['title'] ?? 'Safety Alert').toString(),
                              style: TextStyle(color: AppColors.ink, fontSize: 14)),
                          subtitle: Text(
                            ack ? 'Acknowledged by clinician' : 'Active — awaiting clinician response',
                            style: TextStyle(color: AppColors.ink60, fontSize: 12),
                          ),
                        );
                      }),
                  ],
                ),
              );
            },
          ),
        if (link.consent.shareMedications)
          StreamBuilder<List<MedicationLogItem>>(
            stream: MedicationService.instance.streamRecentLogs(link.patientId, limit: 10),
            builder: (context, snap) {
              final today = MedicationService.todayKey();
              final takenToday = (snap.data ?? const [])
                  .where((l) => l.dateKey == today && l.status == 'taken')
                  .toList();
              return AppCard(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Today's Medications",
                        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 6),
                    Text(
                      takenToday.isEmpty
                          ? 'No doses logged yet today.'
                          : 'Taken today: ${takenToday.map((e) => e.medicationName).toSet().join(', ')}',
                      style: TextStyle(color: AppColors.ink70),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
