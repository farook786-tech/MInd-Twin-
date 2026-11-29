import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme/app_theme.dart';

/// In-app real-time Video Telehealth session for scheduled appointments.
///
/// Embeds the session room (`meetingUrl`) in a WebView on Android/iOS (and
/// opens cleanly on Web) while syncing `callStatus` (`waiting` | `active` |
/// `ended`) on `appointments/{appointmentId}` in real time.
class VideoCallScreen extends StatefulWidget {
  final String appointmentId;
  final String meetingUrl;
  final String peerName;

  const VideoCallScreen({
    super.key,
    required this.appointmentId,
    required this.meetingUrl,
    required this.peerName,
  });

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  WebViewController? _controller;
  bool _loading = true;

  DocumentReference<Map<String, dynamic>> get _docRef =>
      FirebaseFirestore.instance.collection('appointments').doc(widget.appointmentId);

  @override
  void initState() {
    super.initState();
    _setCallStatus('active');
    if (!kIsWeb) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted) setState(() => _loading = false);
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.meetingUrl));
    } else {
      _loading = false;
    }
  }

  Future<void> _setCallStatus(String status) async {
    try {
      await _docRef.update({
        'callStatus': status,
        'callUpdatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Non-fatal if offline or status already transitioned.
    }
  }

  @override
  void dispose() {
    _setCallStatus('ended');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppTheme.cardDark,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Session with ${widget.peerName}', style: const TextStyle(fontSize: 16)),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _docRef.snapshots(),
              builder: (context, snap) {
                final status = (snap.data?.data()?['callStatus'] ?? 'active').toString();
                return Text(
                  'Live status: ${status.toUpperCase()}',
                  style: TextStyle(fontSize: 11, color: AppTheme.safeGreen),
                );
              },
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_new),
            tooltip: 'Open in external browser',
            onPressed: () => launchUrl(
              Uri.parse(widget.meetingUrl),
              mode: LaunchMode.externalApplication,
            ),
          ),
          IconButton(
            icon: Icon(Icons.call_end, color: AppTheme.riskRed),
            tooltip: 'End session',
            onPressed: () async {
              await _setCallStatus('ended');
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: kIsWeb
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.videocam_rounded, size: 64, color: AppTheme.accentCyan),
                    const SizedBox(height: 14),
                    Text(
                      'Telehealth Room Ready',
                      style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Your session status is synced in real time. Launch the encrypted video room in a browser tab.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.ink70),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.safeGreen),
                      onPressed: () => launchUrl(
                        Uri.parse(widget.meetingUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.video_call),
                      label: const Text('Launch Video Room'),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                if (_controller != null) WebViewWidget(controller: _controller!),
                if (_loading) const Center(child: CircularProgressIndicator()),
              ],
            ),
    );
  }
}
