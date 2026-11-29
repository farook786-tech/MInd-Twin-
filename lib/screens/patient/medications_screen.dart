import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../services/auth_service.dart';
import '../../services/medication_service.dart';

/// Real-time Patient Medication & Adherence Tracker.
class MedicationsScreen extends StatelessWidget {
  const MedicationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = AuthService().currentUserId;
    if (uid == null) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundDark,
        appBar: AppBar(backgroundColor: AppTheme.cardDark, title: const Text('Medications')),
        body: const Center(child: Text('Please sign in first.')),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Medications & Adherence'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryIndigo,
        onPressed: () => _showAddDialog(context, uid),
        icon: const Icon(Icons.add),
        label: const Text('Add Medication'),
      ),
      body: StreamBuilder<List<MedicationItem>>(
        stream: MedicationService.instance.streamMedications(uid),
        builder: (context, medSnap) {
          if (medSnap.hasError) {
            return Center(child: Text('Error: ${medSnap.error}', style: TextStyle(color: AppTheme.riskRed)));
          }
          if (!medSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final meds = medSnap.data!;
          return StreamBuilder<List<MedicationLogItem>>(
            stream: MedicationService.instance.streamRecentLogs(uid),
            builder: (context, logSnap) {
              final logs = logSnap.data ?? const <MedicationLogItem>[];
              final today = MedicationService.todayKey();
              final todayStatus = <String, String>{};
              for (final log in logs) {
                if (log.dateKey == today && !todayStatus.containsKey(log.medicationId)) {
                  todayStatus[log.medicationId] = log.status;
                }
              }
              final adherence = MedicationService.computeSevenDayAdherence(meds, logs);

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                children: [
                  AppCard(
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: AppTheme.safeGreen.withValues(alpha: 0.2),
                          child: Text(
                            '${adherence.round()}%',
                            style: TextStyle(
                              color: AppTheme.safeGreen,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '7-Day Medication Adherence',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                meds.isEmpty
                                    ? 'Add your prescribed medications to track daily doses.'
                                    : '${todayStatus.values.where((s) => s == 'taken').length} of ${meds.length} taken today',
                                style: TextStyle(color: AppColors.ink70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (meds.isEmpty)
                    AppCard(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          'No active medications yet. Tap "Add Medication" or ask your therapist to add your prescription.',
                          style: TextStyle(color: AppColors.ink70),
                        ),
                      ),
                    )
                  else
                    ...meds.map((med) {
                      final status = todayStatus[med.id];
                      return AppCard(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.medication_rounded, color: AppTheme.accentCyan),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${med.name} • ${med.dosage}',
                                    style: TextStyle(
                                      color: AppColors.ink,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                if (med.prescribedByRole == 'therapist')
                                  Chip(
                                    label: const Text('Prescribed', style: TextStyle(fontSize: 11)),
                                    backgroundColor: AppTheme.primaryIndigo.withValues(alpha: 0.25),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text('Schedule: ${med.schedule}', style: TextStyle(color: AppColors.ink70, fontSize: 13)),
                            if (med.instructions.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(med.instructions, style: TextStyle(color: AppColors.ink60, fontSize: 12)),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: status == 'taken'
                                          ? AppTheme.safeGreen
                                          : AppTheme.primaryIndigo,
                                    ),
                                    onPressed: status == 'taken'
                                        ? null
                                        : () => _log(context, med, 'taken'),
                                    icon: Icon(status == 'taken' ? Icons.check_circle : Icons.check, size: 18),
                                    label: Text(status == 'taken' ? 'Taken Today' : 'Mark Taken'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                OutlinedButton(
                                  onPressed: status == 'skipped' ? null : () => _log(context, med, 'skipped'),
                                  child: Text(status == 'skipped' ? 'Skipped' : 'Skip'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _log(BuildContext context, MedicationItem med, String status) async {
    try {
      await MedicationService.instance.logDose(medication: med, status: status);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${med.name} marked as $status for today.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not log dose: $e'), backgroundColor: AppTheme.riskRed),
        );
      }
    }
  }

  Future<void> _showAddDialog(BuildContext context, String uid) async {
    final nameCtrl = TextEditingController();
    final dosageCtrl = TextEditingController();
    final scheduleCtrl = TextEditingController(text: 'Once daily (morning)');
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Add Medication'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Medication name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: dosageCtrl,
                  decoration: const InputDecoration(labelText: 'Dosage (e.g. 50 mg)'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: scheduleCtrl,
                  decoration: const InputDecoration(labelText: 'Schedule'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Instructions (optional)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (!(formKey.currentState?.validate() ?? false)) return;
              await MedicationService.instance.addMedication(
                patientId: uid,
                name: nameCtrl.text,
                dosage: dosageCtrl.text,
                schedule: scheduleCtrl.text,
                instructions: noteCtrl.text,
                prescribedByRole: 'patient',
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
