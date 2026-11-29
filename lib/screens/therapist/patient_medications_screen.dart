import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../services/auth_service.dart';
import '../../services/medication_service.dart';

/// Therapist view for prescribing medications and monitoring real-time adherence.
class PatientMedicationsScreen extends StatelessWidget {
  final String patientId;
  final String patientName;

  const PatientMedicationsScreen({
    super.key,
    required this.patientId,
    required this.patientName,
  });

  @override
  Widget build(BuildContext context) {
    final therapistId = AuthService().currentUserId;
    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: Text('Medications • $patientName'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryIndigo,
        onPressed: () => _showPrescribeDialog(context, therapistId),
        icon: const Icon(Icons.add),
        label: const Text('Prescribe'),
      ),
      body: StreamBuilder<List<MedicationItem>>(
        stream: MedicationService.instance.streamMedications(patientId, activeOnly: false),
        builder: (context, medSnap) {
          if (!medSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final meds = medSnap.data!;
          final activeMeds = meds.where((m) => m.active).toList();
          return StreamBuilder<List<MedicationLogItem>>(
            stream: MedicationService.instance.streamRecentLogs(patientId),
            builder: (context, logSnap) {
              final logs = logSnap.data ?? const <MedicationLogItem>[];
              final adherence = MedicationService.computeSevenDayAdherence(activeMeds, logs);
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
                            style: TextStyle(color: AppTheme.safeGreen, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('7-Day Adherence',
                                  style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 4),
                              Text('${activeMeds.length} active prescriptions • ${logs.length} recent logs',
                                  style: TextStyle(color: AppColors.ink70, fontSize: 13)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (meds.isEmpty)
                    AppCard(
                      child: Text('No medications recorded for $patientName.', style: TextStyle(color: AppColors.ink70)),
                    )
                  else
                    ...meds.map((m) => AppCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${m.name} (${m.dosage})',
                                style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
                            subtitle: Text(
                              '${m.schedule}${m.instructions.isNotEmpty ? '\n${m.instructions}' : ''}',
                              style: TextStyle(color: AppColors.ink70, fontSize: 12),
                            ),
                            value: m.active,
                            onChanged: (v) => MedicationService.instance.setMedicationActive(m.id, v),
                          ),
                        )),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showPrescribeDialog(BuildContext context, String? therapistId) async {
    final nameCtrl = TextEditingController();
    final dosageCtrl = TextEditingController();
    final scheduleCtrl = TextEditingController(text: 'Once daily (morning)');
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Prescribe Medication'),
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
                  decoration: const InputDecoration(labelText: 'Clinical instructions'),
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
                patientId: patientId,
                therapistId: therapistId,
                name: nameCtrl.text,
                dosage: dosageCtrl.text,
                schedule: scheduleCtrl.text,
                instructions: noteCtrl.text,
                prescribedByRole: 'therapist',
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Prescribe'),
          ),
        ],
      ),
    );
  }
}
