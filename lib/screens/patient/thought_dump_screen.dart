import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/auth_service.dart';

class ThoughtDumpResult {
  final String text;
  final String sentiment;

  const ThoughtDumpResult({required this.text, required this.sentiment});
}

class ThoughtDumpScreen extends StatefulWidget {
  const ThoughtDumpScreen({super.key});

  @override
  State<ThoughtDumpScreen> createState() => _ThoughtDumpScreenState();
}

class _ThoughtDumpScreenState extends State<ThoughtDumpScreen> {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _situationCtrl = TextEditingController();
  final TextEditingController _autoThoughtCtrl = TextEditingController();
  final TextEditingController _reframeCtrl = TextEditingController();

  String _sentiment = 'neutral';
  String _distortion = 'Catastrophizing';
  int _intensityBefore = 7;
  int _intensityAfter = 4;
  bool _savingCbt = false;

  static const List<String> _distortions = [
    'Catastrophizing',
    'All-or-Nothing Thinking',
    'Mind Reading',
    'Overgeneralization',
    'Emotional Reasoning',
    'Should Statements',
    'Self-Blame',
  ];

  @override
  void dispose() {
    _controller.dispose();
    _situationCtrl.dispose();
    _autoThoughtCtrl.dispose();
    _reframeCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveCbtReframe() async {
    final autoText = _autoThoughtCtrl.text.trim();
    final reframe = _reframeCtrl.text.trim();
    if (autoText.isEmpty || reframe.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your automatic thought and balanced reframe.')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _savingCbt = true);
    try {
      final therapistId = await AuthService().loadTherapistId();
      await FirebaseFirestore.instance.collection('journal_entries').add({
        'patientId': user.uid,
        'therapistId': therapistId,
        'source': 'cbt_reframe',
        'text': autoText,
        'situation': _situationCtrl.text.trim(),
        'distortion': _distortion,
        'reframedThought': reframe,
        'intensityBefore': _intensityBefore,
        'intensityAfter': _intensityAfter,
        'createdAt': FieldValue.serverTimestamp(),
        'clientCreatedAt': Timestamp.now(),
      });
      if (!mounted) return;
      Navigator.of(context).pop(
        ThoughtDumpResult(text: '$autoText -> $reframe', sentiment: 'positive'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingCbt = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save CBT reframe: $e'), backgroundColor: AppTheme.riskRed),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundDark,
        appBar: AppBar(
          backgroundColor: AppTheme.cardDark,
          title: const Text('Thought Dump & CBT'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Quick Dump'),
              Tab(text: '3-Step CBT Reframe'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: _controller,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      hintText: 'Write whatever is on your mind...',
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButton<String>(
                    value: _sentiment,
                    dropdownColor: AppTheme.cardDark,
                    items: const [
                      DropdownMenuItem(value: 'positive', child: Text('Positive')),
                      DropdownMenuItem(value: 'neutral', child: Text('Neutral')),
                      DropdownMenuItem(value: 'negative', child: Text('Negative')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _sentiment = value);
                    },
                  ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop(
                          ThoughtDumpResult(text: _controller.text.trim(), sentiment: _sentiment),
                        );
                      },
                      child: const Text('Save Thought Dump'),
                    ),
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('1. What happened? (Situation)',
                      style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _situationCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(hintText: 'Briefly describe the trigger or event...', filled: true),
                  ),
                  const SizedBox(height: 14),
                  Text('2. Automatic Thought & Pattern',
                      style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _autoThoughtCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(hintText: 'What went through your mind?', filled: true),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _distortion,
                    dropdownColor: AppTheme.cardDark,
                    decoration: const InputDecoration(labelText: 'Thinking pattern', filled: true),
                    items: _distortions.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _distortion = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text('Distress before: $_intensityBefore / 10', style: TextStyle(color: AppColors.ink70)),
                  Slider(
                    value: _intensityBefore.toDouble(),
                    min: 1,
                    max: 10,
                    divisions: 9,
                    onChanged: (v) => setState(() => _intensityBefore = v.round()),
                  ),
                  const SizedBox(height: 10),
                  Text('3. Balanced Reframed Thought',
                      style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _reframeCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'What is a kinder, evidence-based perspective?',
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Distress after reframing: $_intensityAfter / 10', style: TextStyle(color: AppColors.ink70)),
                  Slider(
                    value: _intensityAfter.toDouble(),
                    min: 1,
                    max: 10,
                    divisions: 9,
                    activeColor: AppTheme.safeGreen,
                    onChanged: (v) => setState(() => _intensityAfter = v.round()),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.safeGreen),
                      onPressed: _savingCbt ? null : _saveCbtReframe,
                      icon: _savingCbt
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.psychology_alt_rounded),
                      label: const Text('Save CBT Reframe to Session Brief'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
