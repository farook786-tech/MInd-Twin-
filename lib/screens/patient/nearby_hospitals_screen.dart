import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../services/emergency_contacts.dart';
import '../../services/hospital_locator_service.dart';

/// Real-time nearby emergency hospital & clinic finder using device GPS.
class NearbyHospitalsScreen extends StatefulWidget {
  const NearbyHospitalsScreen({super.key});

  @override
  State<NearbyHospitalsScreen> createState() => _NearbyHospitalsScreenState();
}

class _NearbyHospitalsScreenState extends State<NearbyHospitalsScreen> {
  bool _loading = true;
  String? _error;
  HospitalSearchResult? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await HospitalLocatorService.findNearbyHospitals();
      if (!mounted) return;
      setState(() {
        _result = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Nearby Hospitals & Clinics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh GPS',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            color: AppTheme.riskRed.withValues(alpha: 0.14),
            child: Row(
              children: [
                Icon(Icons.local_hospital_rounded, color: AppTheme.riskRed),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'In an immediate life-threatening emergency, call 112 right away.',
                    style: TextStyle(color: AppColors.ink, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: () => EmergencyContacts.call('112'),
                  child: const Text('Call 112'),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan),
                onPressed: () => HospitalLocatorService.openGoogleMapsSearch(
                  position: _result?.position,
                ),
                icon: const Icon(Icons.map_rounded),
                label: const Text('Open Live Hospitals in Google Maps'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Finding nearby hospitals via GPS...'),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_off_rounded, size: 52, color: AppTheme.warningAmber),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: AppColors.ink)),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry GPS'),
              ),
            ],
          ),
        ),
      );
    }

    final res = _result;
    if (res == null || res.hospitals.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            res?.warning ?? 'No hospitals found within 10 km. Use Google Maps below.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.ink70),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: res.hospitals.length,
      itemBuilder: (context, index) {
        final h = res.hospitals[index];
        return AppCard(
          margin: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    h.emergency ? Icons.local_hospital_rounded : Icons.medical_services_outlined,
                    color: h.emergency ? AppTheme.riskRed : AppTheme.accentCyan,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      h.name,
                      style: TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryIndigo.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${h.distanceKm.toStringAsFixed(1)} km',
                      style: TextStyle(color: AppTheme.accentCyan, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              if (h.address != null) ...[
                const SizedBox(height: 6),
                Text(h.address!, style: TextStyle(color: AppColors.ink70, fontSize: 13)),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => HospitalLocatorService.openDirections(h.lat, h.lng, label: h.name),
                      icon: const Icon(Icons.directions, size: 18),
                      label: const Text('Directions'),
                    ),
                  ),
                  if (h.phone != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.safeGreen),
                        onPressed: () => EmergencyContacts.call(h.phone!),
                        icon: const Icon(Icons.call, size: 18),
                        label: const Text('Call'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
