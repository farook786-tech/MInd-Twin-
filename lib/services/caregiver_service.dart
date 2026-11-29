import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'auth_service.dart';

@immutable
class CaregiverConsent {
  final bool shareCrisisAlerts;
  final bool shareWellnessStatus;
  final bool shareMedications;

  const CaregiverConsent({
    this.shareCrisisAlerts = true,
    this.shareWellnessStatus = true,
    this.shareMedications = false,
  });

  factory CaregiverConsent.fromMap(Map<String, dynamic>? m) {
    final map = m ?? const <String, dynamic>{};
    return CaregiverConsent(
      shareCrisisAlerts: map['shareCrisisAlerts'] == true,
      shareWellnessStatus: map['shareWellnessStatus'] == true,
      shareMedications: map['shareMedications'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'shareCrisisAlerts': shareCrisisAlerts,
        'shareWellnessStatus': shareWellnessStatus,
        'shareMedications': shareMedications,
      };
}

@immutable
class CaregiverLink {
  final String id;
  final String patientId;
  final String patientName;
  final String caregiverEmail;
  final String? caregiverUid;
  final String? caregiverName;
  final String status; // 'pending' | 'active' | 'revoked'
  final CaregiverConsent consent;

  const CaregiverLink({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.caregiverEmail,
    this.caregiverUid,
    this.caregiverName,
    required this.status,
    required this.consent,
  });

  factory CaregiverLink.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CaregiverLink(
      id: doc.id,
      patientId: (d['patientId'] ?? '').toString(),
      patientName: (d['patientName'] ?? 'Patient').toString(),
      caregiverEmail: (d['caregiverEmail'] ?? '').toString(),
      caregiverUid: d['caregiverUid']?.toString(),
      caregiverName: d['caregiverName']?.toString(),
      status: (d['status'] ?? 'pending').toString(),
      consent: CaregiverConsent.fromMap((d['consent'] as Map?)?.cast<String, dynamic>()),
    );
  }
}

/// Manages consent-gated Caregiver / Family Companion links in real time.
class CaregiverService {
  CaregiverService._();
  static final CaregiverService instance = CaregiverService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<CaregiverLink>> streamMyCaregivers(String patientId) {
    return _db
        .collection('caregiver_links')
        .where('patientId', isEqualTo: patientId)
        .snapshots()
        .map((s) => s.docs.map(CaregiverLink.fromDoc).toList());
  }

  Stream<List<CaregiverLink>> streamLinksForCaregiverEmail(String email) {
    return _db
        .collection('caregiver_links')
        .where('caregiverEmail', isEqualTo: email.trim().toLowerCase())
        .snapshots()
        .map((s) => s.docs.map(CaregiverLink.fromDoc).toList());
  }

  Future<void> inviteCaregiver({
    required String caregiverEmail,
    required CaregiverConsent consent,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Sign in required.');
    final name = AuthService().getCurrentUser()?['name']?.toString().trim();
    final patientName = (name != null && name.isNotEmpty)
        ? name
        : (user.displayName?.trim().isNotEmpty == true ? user.displayName!.trim() : 'Patient');

    final normalizedEmail = caregiverEmail.trim().toLowerCase();
    final id = '${user.uid}_pending_${DateTime.now().millisecondsSinceEpoch}';
    await _db.collection('caregiver_links').doc(id).set({
      'patientId': user.uid,
      'patientName': patientName,
      'caregiverEmail': normalizedEmail,
      'status': 'pending',
      'consent': consent.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateConsent(String linkId, CaregiverConsent consent) async {
    await _db.collection('caregiver_links').doc(linkId).update({
      'consent': consent.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> revokeLink(String linkId) async {
    await _db.collection('caregiver_links').doc(linkId).delete();
  }

  Future<void> acceptPendingInvite(CaregiverLink pending) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Sign in required.');
    final activeId = '${pending.patientId}_${user.uid}';
    final batch = _db.batch();
    batch.set(_db.collection('caregiver_links').doc(activeId), {
      'patientId': pending.patientId,
      'patientName': pending.patientName,
      'caregiverEmail': pending.caregiverEmail,
      'caregiverUid': user.uid,
      'caregiverName': user.displayName ?? user.email ?? 'Caregiver',
      'status': 'active',
      'consent': pending.consent.toMap(),
      'pendingLinkId': pending.id,
      'acceptedAt': FieldValue.serverTimestamp(),
    });
    batch.update(_db.collection('caregiver_links').doc(pending.id), {
      'status': 'active',
      'caregiverUid': user.uid,
      'caregiverName': user.displayName ?? user.email ?? 'Caregiver',
      'acceptedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}
