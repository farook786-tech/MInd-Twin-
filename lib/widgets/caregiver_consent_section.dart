import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../services/auth_service.dart';
import '../services/caregiver_service.dart';

/// Real-time Patient UI for inviting and managing consent-gated caregivers.
class CaregiverConsentSection extends StatelessWidget {
  const CaregiverConsentSection({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = AuthService().currentUserId;
    if (uid == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.ink.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.family_restroom_rounded, color: AppTheme.accentCyan),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Family / Caregiver Access',
                  style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              TextButton.icon(
                onPressed: () => _showInviteDialog(context),
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('Invite'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Choose exactly what a trusted family member can see. Private journals and AI chats are NEVER shared.',
            style: TextStyle(color: AppColors.ink70, fontSize: 12),
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<CaregiverLink>>(
            stream: CaregiverService.instance.streamMyCaregivers(uid),
            builder: (context, snap) {
              final links = snap.data ?? const <CaregiverLink>[];
              if (links.isEmpty) {
                return Text(
                  'No caregivers linked yet.',
                  style: TextStyle(color: AppColors.ink60, fontSize: 13),
                );
              }
              return Column(
                children: links.map((link) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.backgroundDark.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                link.caregiverEmail,
                                style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Chip(
                              label: Text(link.status.toUpperCase(), style: const TextStyle(fontSize: 10)),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (link.status == 'pending')
                              IconButton(
                                icon: Icon(Icons.email_outlined, color: AppTheme.accentCyan, size: 20),
                                tooltip: 'Send invite email',
                                onPressed: () => _openInviteEmail(
                                  caregiverEmail: link.caregiverEmail,
                                  patientName: link.patientName,
                                ),
                              ),
                            IconButton(
                              icon: Icon(Icons.delete_outline, color: AppTheme.riskRed, size: 20),
                              tooltip: 'Revoke access',
                              onPressed: () => CaregiverService.instance.revokeLink(link.id),
                            ),
                          ],
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Share crisis / SOS alerts', style: TextStyle(fontSize: 13)),
                          value: link.consent.shareCrisisAlerts,
                          onChanged: (v) => CaregiverService.instance.updateConsent(
                            link.id,
                            CaregiverConsent(
                              shareCrisisAlerts: v,
                              shareWellnessStatus: link.consent.shareWellnessStatus,
                              shareMedications: link.consent.shareMedications,
                            ),
                          ),
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Share wellness status', style: TextStyle(fontSize: 13)),
                          value: link.consent.shareWellnessStatus,
                          onChanged: (v) => CaregiverService.instance.updateConsent(
                            link.id,
                            CaregiverConsent(
                              shareCrisisAlerts: link.consent.shareCrisisAlerts,
                              shareWellnessStatus: v,
                              shareMedications: link.consent.shareMedications,
                            ),
                          ),
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Share medication adherence', style: TextStyle(fontSize: 13)),
                          value: link.consent.shareMedications,
                          onChanged: (v) => CaregiverService.instance.updateConsent(
                            link.id,
                            CaregiverConsent(
                              shareCrisisAlerts: link.consent.shareCrisisAlerts,
                              shareWellnessStatus: link.consent.shareWellnessStatus,
                              shareMedications: v,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showInviteDialog(BuildContext context) async {
    final emailCtrl = TextEditingController();
    bool alerts = true;
    bool wellness = true;
    bool meds = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('Invite Caregiver'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Caregiver email',
                    hintText: 'family@example.com',
                  ),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Share crisis / SOS alerts'),
                  value: alerts,
                  onChanged: (v) => setState(() => alerts = v ?? true),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Share wellness status'),
                  value: wellness,
                  onChanged: (v) => setState(() => wellness = v ?? true),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Share medication adherence'),
                  value: meds,
                  onChanged: (v) => setState(() => meds = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final email = emailCtrl.text.trim();
                if (email.isEmpty || !email.contains('@')) return;
                await CaregiverService.instance.inviteCaregiver(
                  caregiverEmail: email,
                  consent: CaregiverConsent(
                    shareCrisisAlerts: alerts,
                    shareWellnessStatus: wellness,
                    shareMedications: meds,
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _openInviteEmail(
                  caregiverEmail: email,
                  patientName: AuthService().getCurrentUser()?['name']?.toString() ?? 'Your family member',
                );
              },
              child: const Text('Send Invite'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openInviteEmail({
    required String caregiverEmail,
    required String patientName,
  }) async {
    final subject = Uri.encodeComponent('MindTwin Caregiver Invitation from $patientName');
    final body = Uri.encodeComponent(
      'Hi,\n\n$patientName has invited you as a trusted Caregiver on MindTwin.\n\n'
      'To accept:\n'
      '1. Open the MindTwin app and sign in with this email ($caregiverEmail).\n'
      '2. Go to Privacy -> Open Caregiver Companion View.\n'
      '3. Tap "Accept Caregiver Access".\n',
    );
    final uri = Uri.parse('mailto:$caregiverEmail?subject=$subject&body=$body');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
