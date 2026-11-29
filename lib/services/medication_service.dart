import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'auth_service.dart';

@immutable
class MedicationItem {
  final String id;
  final String patientId;
  final String? therapistId;
  final String name;
  final String dosage;
  final String schedule;
  final String instructions;
  final bool active;
  final String prescribedByRole;

  const MedicationItem({
    required this.id,
    required this.patientId,
    this.therapistId,
    required this.name,
    required this.dosage,
    required this.schedule,
    required this.instructions,
    required this.active,
    required this.prescribedByRole,
  });

  factory MedicationItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return MedicationItem(
      id: doc.id,
      patientId: (d['patientId'] ?? '').toString(),
      therapistId: d['therapistId']?.toString(),
      name: (d['name'] ?? '').toString(),
      dosage: (d['dosage'] ?? '').toString(),
      schedule: (d['schedule'] ?? 'Daily').toString(),
      instructions: (d['instructions'] ?? '').toString(),
      active: d['active'] == true,
      prescribedByRole: (d['prescribedByRole'] ?? 'patient').toString(),
    );
  }
}

@immutable
class MedicationLogItem {
  final String id;
  final String medicationId;
  final String medicationName;
  final String status; // 'taken' | 'skipped'
  final String dateKey; // yyyy-MM-dd
  final DateTime? loggedAt;

  const MedicationLogItem({
    required this.id,
    required this.medicationId,
    required this.medicationName,
    required this.status,
    required this.dateKey,
    this.loggedAt,
  });

  factory MedicationLogItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final ts = d['loggedAt'];
    return MedicationLogItem(
      id: doc.id,
      medicationId: (d['medicationId'] ?? '').toString(),
      medicationName: (d['medicationName'] ?? '').toString(),
      status: (d['status'] ?? 'taken').toString(),
      dateKey: (d['dateKey'] ?? '').toString(),
      loggedAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}

/// Real-time Firestore service for medications and daily adherence logs.
class MedicationService {
  MedicationService._();
  static final MedicationService instance = MedicationService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String todayKey([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Stream<List<MedicationItem>> streamMedications(String patientId, {bool activeOnly = true}) {
    Query<Map<String, dynamic>> q = _db
        .collection('medications')
        .where('patientId', isEqualTo: patientId);
    if (activeOnly) {
      q = q.where('active', isEqualTo: true);
    }
    return q.orderBy('createdAt', descending: true).snapshots().map(
          (snap) => snap.docs.map(MedicationItem.fromDoc).toList(),
        );
  }

  Stream<List<MedicationLogItem>> streamRecentLogs(String patientId, {int limit = 50}) {
    return _db
        .collection('medication_logs')
        .where('patientId', isEqualTo: patientId)
        .orderBy('loggedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map(MedicationLogItem.fromDoc).toList());
  }

  Future<void> addMedication({
    required String patientId,
    String? therapistId,
    required String name,
    required String dosage,
    required String schedule,
    String instructions = '',
    required String prescribedByRole,
  }) async {
    final resolvedTherapist = therapistId ?? await AuthService().loadTherapistId();
    await _db.collection('medications').add({
      'patientId': patientId,
      'therapistId': resolvedTherapist,
      'name': name.trim(),
      'dosage': dosage.trim(),
      'schedule': schedule.trim(),
      'instructions': instructions.trim(),
      'active': true,
      'prescribedByRole': prescribedByRole,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setMedicationActive(String medId, bool active) async {
    await _db.collection('medications').doc(medId).update({
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> logDose({
    required MedicationItem medication,
    required String status, // 'taken' | 'skipped'
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Sign in required.');
    final therapistId = medication.therapistId ?? await AuthService().loadTherapistId();
    final key = todayKey();
    await _db.collection('medication_logs').add({
      'patientId': user.uid,
      'therapistId': therapistId,
      'medicationId': medication.id,
      'medicationName': medication.name,
      'status': status,
      'dateKey': key,
      'loggedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Computes 7-day adherence percentage across active medications & logs.
  static double computeSevenDayAdherence(
    List<MedicationItem> meds,
    List<MedicationLogItem> logs,
  ) {
    if (meds.isEmpty) return 100.0;
    final now = DateTime.now();
    final keys = List.generate(
      7,
      (i) => todayKey(now.subtract(Duration(days: i))),
    ).toSet();
    final takenPairs = <String>{};
    for (final log in logs) {
      if (log.status == 'taken' && keys.contains(log.dateKey)) {
        takenPairs.add('${log.medicationId}_${log.dateKey}');
      }
    }
    final expected = meds.length * 7;
    if (expected <= 0) return 100.0;
    return ((takenPairs.length / expected) * 100).clamp(0.0, 100.0);
  }
}
