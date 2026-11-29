import 'package:flutter_test/flutter_test.dart';
import 'package:mindtwin/services/medication_service.dart';

void main() {
  test('computeSevenDayAdherence returns 100% when no active medications', () {
    expect(MedicationService.computeSevenDayAdherence(const [], const []), 100.0);
  });

  test('computeSevenDayAdherence computes unique taken med-days over 7 days', () {
    final meds = [
      const MedicationItem(
        id: 'm1',
        patientId: 'p1',
        name: 'Sertraline',
        dosage: '50 mg',
        schedule: 'Daily',
        instructions: '',
        active: true,
        prescribedByRole: 'therapist',
      ),
    ];
    final today = MedicationService.todayKey();
    final logs = [
      MedicationLogItem(
        id: 'l1',
        medicationId: 'm1',
        medicationName: 'Sertraline',
        status: 'taken',
        dateKey: today,
      ),
      MedicationLogItem(
        id: 'l2',
        medicationId: 'm1',
        medicationName: 'Sertraline',
        status: 'taken',
        dateKey: today, // duplicate same day should not double count
      ),
    ];
    final pct = MedicationService.computeSevenDayAdherence(meds, logs);
    expect(pct, closeTo(100.0 / 7.0, 0.01));
  });
}
