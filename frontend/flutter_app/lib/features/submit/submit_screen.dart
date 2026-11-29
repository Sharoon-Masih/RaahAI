// lib/features/submit/submit_screen.dart

import 'dart:async';
import 'dart:io' as io;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/providers/cases_provider.dart';
import '../../core/models/case_model.dart';

class SubmitScreen extends StatefulWidget {
  const SubmitScreen({super.key});

  @override
  State<SubmitScreen> createState() => _SubmitScreenState();
}

class _SubmitScreenState extends State<SubmitScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();
  final _textController = TextEditingController();
  
  String _source = 'manual';
  bool _isSimulatingPipeline = false;
  int _currentSimulationStep = 0;
  CaseObject? _simulationResult;

  // Pipeline flow timer and error handling states
  Timer? _pipelineTimer;
  int _pipelineElapsedSeconds = 0;
  String? _rawFlowError;
  String? _rawFlowWarning;
  bool _rawFlowTimeout = false;

  // Spreadsheet state
  bool _isUploadingSpreadsheet = false;
  String? _spreadsheetName;
  int _totalRows = 0;
  int _processedRows = 0;
  int _flaggedRows = 0;
  int _failedRows = 0;
  List<String> _spreadsheetLogs = [];


  final List<String> _steps = [
    'Intake Agent: Extracting case text & normalizing demographics...',
    'Validation Agent: Running fraud & duplication screening...',
    'Severity Agent: Evaluating score and urgency triage...',
    'Action Agent: Synthesizing resource & relief plan...',
    'Dispatch Agent: Formulating SMS and assigning volunteer queues...',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _textController.dispose();
    _pipelineTimer?.cancel();
    super.dispose();
  }

  void _startPipelineSimulation(String rawText) async {
    _pipelineTimer?.cancel();
    
    setState(() {
      _isSimulatingPipeline = true;
      _currentSimulationStep = 1;
      _simulationResult = null;
      _rawFlowError = null;
      _rawFlowWarning = null;
      _rawFlowTimeout = false;
      _pipelineElapsedSeconds = 0;
    });

    // Timed stage progression:
    // 0–4s: Stage 1 active
    // 4–8s: Stage 2 active
    // 8–13s: Stage 3 active
    // 13–18s: Stage 4 active
    // 18s+: Stage 5 active
    _pipelineTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _pipelineElapsedSeconds++;
        if (_pipelineElapsedSeconds < 4) {
          _currentSimulationStep = 1;
        } else if (_pipelineElapsedSeconds < 8) {
          _currentSimulationStep = 2;
        } else if (_pipelineElapsedSeconds < 13) {
          _currentSimulationStep = 3;
        } else if (_pipelineElapsedSeconds < 18) {
          _currentSimulationStep = 4;
        } else {
          _currentSimulationStep = 5;
        }
      });
    });

    // Fire off the concurrent backend request
    try {
      final casesProvider = Provider.of<CasesProvider>(context, listen: false);
      final initialResult = await casesProvider.submitRawCase(rawText).timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          _pipelineTimer?.cancel();
          if (mounted) {
            setState(() {
              _rawFlowTimeout = true;
              _rawFlowError = "Received, still processing. Check Applications.";
            });
          }
          throw TimeoutException('Triage timed out');
        },
      );

      if (!mounted) return;

      if (initialResult == null) {
        _pipelineTimer?.cancel();
        setState(() {
          _rawFlowError = casesProvider.errorMessage ?? "System error. Please try again in a few seconds.";
        });
        return;
      }

      CaseObject finalResult = initialResult;

      // If backend returned 'processing', poll every 2s up to 60s
      if (initialResult.dispatchStatus.toUpperCase() == 'PROCESSING') {
        final startTime = DateTime.now();
        bool isDone = false;

        while (!isDone && DateTime.now().difference(startTime).inSeconds < 60) {
          await Future.delayed(const Duration(seconds: 2));
          if (!mounted) {
            _pipelineTimer?.cancel();
            return;
          }

          final statusData = await casesProvider.pollCaseStatus(initialResult.caseId);
          if (statusData != null) {
            final stage = (statusData['pipeline_stage'] ?? '').toString().toLowerCase();
            final dStatus = (statusData['dispatch_status'] ?? '').toString().toUpperCase();
            final mappedStatus = (statusData['status'] ?? '').toString().toLowerCase();

            // Advance UI pipeline stage dynamically based on real backend progress
            setState(() {
              if (stage.contains('validation')) {
                _currentSimulationStep = 2;
              } else if (stage.contains('severity')) {
                _currentSimulationStep = 3;
              } else if (stage.contains('action')) {
                _currentSimulationStep = 4;
              } else if (stage.contains('dispatch') || dStatus == 'DISPATCHED' || dStatus == 'PENDING_MANUAL' || dStatus == 'FAILED') {
                _currentSimulationStep = 5;
              }
            });

            // Terminal state reached
            if (dStatus == 'DISPATCHED' ||
                dStatus == 'PENDING_MANUAL' ||
                dStatus == 'FAILED' ||
                mappedStatus == 'dispatched' ||
                mappedStatus == 'received_for_review' ||
                mappedStatus == 'storage_error') {
              isDone = true;
              if (statusData['case'] != null && statusData['case'] is Map) {
                finalResult = CaseObject.fromJson(Map<String, dynamic>.from(statusData['case']));
              }
            }
          }
        }

        // If polling reached 60s limit without completing
        if (!isDone) {
          _pipelineTimer?.cancel();
          setState(() {
            _rawFlowTimeout = true;
            _rawFlowError = "Received, still processing. Check Applications.";
          });
          return;
        }
      }

      _pipelineTimer?.cancel();
      if (!mounted) return;

      // Check validation and dispatch conditions using status field
      if (finalResult.validationStatus == 'INVALID') {
        final reason = finalResult.validationReasons.isNotEmpty ? finalResult.validationReasons[0] : 'Unknown';
        setState(() {
          _rawFlowError = "This submission was flagged as invalid. Reason: $reason";
        });
      } else if (finalResult.dispatchStatus == 'PENDING_MANUAL' || finalResult.validationStatus == 'NEED_MORE_INFO') {
        setState(() {
          _rawFlowWarning = "Application received and queued for review. Ticket: ${finalResult.ticketId ?? 'TKT-PENDING'}";
          _simulationResult = finalResult;
        });
      } else if (finalResult.dispatchStatus == 'FAILED') {
        setState(() {
          _rawFlowError = "Application received but failed processing. Please check Applications.";
        });
      } else {
        setState(() {
          _simulationResult = finalResult;
        });
      }

    } catch (e) {
      _pipelineTimer?.cancel();
      if (!mounted) return;
      if (e is TimeoutException) return;

      setState(() {
        _rawFlowError = "System error. Please try again in a few seconds.";
      });
    }
  }




  void _pickSpreadsheet() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx'],
    );

    if (result != null) {
      final file = result.files.single;
      
      Uint8List bytes;
      if (kIsWeb) {
        if (file.bytes != null) {
          bytes = file.bytes!;
        } else {
          return;
        }
      } else {
        if (file.bytes != null) {
          bytes = file.bytes!;
        } else if (file.path != null) {
          bytes = io.File(file.path!).readAsBytesSync();
        } else {
          return;
        }
      }

      if (bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Selected spreadsheet is empty.')),
          );
        }
        return;
      }

      if (!mounted) return;

      setState(() {
        _spreadsheetName = file.name;
        _isUploadingSpreadsheet = true;
        _totalRows = 0;
        _processedRows = 0;
        _flaggedRows = 0;
        _failedRows = 0;
        _spreadsheetLogs = [];
      });

      try {
        final casesProvider = Provider.of<CasesProvider>(context, listen: false);
        final progressStream = casesProvider.submitSpreadsheet(
          fileBytes: bytes,
          filename: file.name,
        );

        await for (final event in progressStream) {
          if (!mounted) return;

          final status = event['status'];
          final rowNum = event['row'] ?? 0;
          final total = event['total'] ?? 0;

          setState(() {
            _totalRows = total;
            String logStatus;

            if (status == 'success') {
              final valStatus = event['validation_status'];
              final caseId = event['case_id'] ?? '';

              if (valStatus == 'NEED_MORE_INFO') {
                _flaggedRows++;
                logStatus = 'FLAGGED: Case $caseId (Need More Info)';
              } else {
                _processedRows++;
                logStatus = 'DISPATCHED: Case $caseId ($valStatus)';
              }
            } else {
              _failedRows++;
              final error = event['error'] ?? 'Pipeline execution failed';
              logStatus = 'FAILED: Row $rowNum — $error';
            }

            _spreadsheetLogs.insert(0, 'Row $rowNum/$total: $logStatus');
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _spreadsheetLogs.insert(0, 'STREAM ERROR: ${e.toString()}');
          });
        }
      } finally {
        if (mounted) {
          setState(() {
            _isUploadingSpreadsheet = false;
          });
        }
      }
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Ingestion Hub'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primaryAccent,
          labelColor: AppColors.primaryAccent,
          unselectedLabelColor: AppColors.textMuted,
          labelStyle: AppTextStyles.labelMedium(fontWeight: FontWeight.bold),
          tabs: const [
            Tab(text: 'Raw AI Triage', icon: Icon(Icons.analytics_outlined)),
            Tab(text: 'Spreadsheet Ingest', icon: Icon(Icons.table_chart_outlined)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // 1. Raw AI Pipeline simulation mode
          _isSimulatingPipeline ? _buildPipelineSimulationUI() : _buildRawInputUI(),

          // 2. Spreadsheet upload & streaming simulation mode
          _buildSpreadsheetUI(),
        ],
      ),
    );
  }

  Widget _buildRawInputUI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Input Raw Aid Application',
              style: AppTextStyles.heading3(color: AppColors.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              'Paste details from manual entries, WhatsApp texts, or emails in Roman Urdu, Urdu, or English. The Multi-Agent Pipeline will structure, triage, and dispatch this.',
              style: AppTextStyles.bodySmall(color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),

            // Source Selector Dropdown
            DropdownButtonFormField<String>(
              initialValue: _source,
              decoration: const InputDecoration(
                labelText: 'Application Source',
              ),
              dropdownColor: AppColors.surfaceElevated,
              items: const [
                DropdownMenuItem(value: 'manual', child: Text('Manual Entry')),
                DropdownMenuItem(value: 'whatsapp', child: Text('WhatsApp Channel')),
                DropdownMenuItem(value: 'email', child: Text('Official Email')),
                DropdownMenuItem(value: 'web_form', child: Text('Google Form / Web')),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _source = val);
              },
            ),
            const SizedBox(height: 20),

            // Multiline application input
            TextFormField(
              controller: _textController,
              maxLines: 8,
              style: AppTextStyles.bodyMedium(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                hintText: 'e.g. Assalam o Alaikum, Mera naam Muhammad Ali hai. Main Orangi Town me rehta hu. Meri tankhwa 12 hazar hai aur ghr me 4 bache hain jin me se 1 bimar hai. Ration ki shaded zaroorat hai, khudara madad karen.',
                alignLabelWithHint: true,
              ),
              validator: (val) {
                if (val == null || val.trim().length < 15) {
                  return 'Please enter a comprehensive application description (min 15 characters)';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),

            // Process button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (_formKey.currentState!.validate()) {
                    _startPipelineSimulation(_textController.text);
                  }
                },
                icon: const Icon(Icons.bolt, size: 20),
                label: const Text('Initiate AI Decision Pipeline'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPipelineSimulationUI() {
    final result = _simulationResult;

    if (_rawFlowError != null || _rawFlowTimeout) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _rawFlowTimeout ? Icons.schedule_outlined : Icons.error_outline_outlined,
                color: _rawFlowTimeout ? AppColors.warning : AppColors.critical,
                size: 64,
              ),
              const SizedBox(height: 12),
              Text(
                _rawFlowTimeout ? 'Processing in Background' : 'Pipeline Request Failed',
                style: AppTextStyles.heading2(color: AppColors.textPrimary),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.critical.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _rawFlowError ?? "System error. Please try again in a few seconds.",
                      style: AppTextStyles.bodyMedium(color: AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _isSimulatingPipeline = false;
                          _rawFlowError = null;
                          _rawFlowTimeout = false;
                        });
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text('Go Back', style: TextStyle(color: AppColors.textPrimary)),
                    ),
                  ),
                  if (_rawFlowTimeout) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          _startPipelineSimulation(_textController.text);
                        },
                        child: const Text('Retry Submission'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (result == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.primaryAccent.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                ),
                child: const CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryAccent),
                  strokeWidth: 5,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'AI Multi-Agent Dispatch Sequencing',
                style: AppTextStyles.heading3(color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                'Processing application through AI pipeline...\nThis takes 15–30 seconds. Please wait.',
                style: AppTextStyles.bodySmall(color: AppColors.textMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: List.generate(_steps.length, (index) {
                    final stepNum = index + 1;
                    final isDone = stepNum < _currentSimulationStep;
                    final isCurrent = stepNum == _currentSimulationStep;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Row(
                        children: [
                          Icon(
                            isDone 
                                ? Icons.check_circle 
                                : (isCurrent ? Icons.sync : Icons.radio_button_off),
                            color: isDone 
                                ? AppColors.primaryAccent 
                                : (isCurrent ? AppColors.secondary : AppColors.textMuted),
                            size: 18,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _steps[index],
                              style: TextStyle(
                                color: isDone 
                                    ? AppColors.textPrimary 
                                    : (isCurrent ? AppColors.secondary : AppColors.textMuted),
                                fontSize: 13,
                                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final showWarning = _rawFlowWarning != null;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              showWarning ? Icons.warning_amber_rounded : Icons.verified_outlined,
              color: showWarning ? AppColors.warning : AppColors.primaryAccent,
              size: 64,
            ),
            const SizedBox(height: 12),
            Text(
              showWarning ? 'Manual Review Required' : 'Dispatch Executed Successfully!',
              style: AppTextStyles.heading2(color: AppColors.textPrimary),
            ),
            const SizedBox(height: 16),

            // Final ticket summary card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: showWarning ? AppColors.warning.withValues(alpha: 0.3) : AppColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        result.ticketId ?? 'TKT-PENDING',
                        style: AppTextStyles.monospace(color: AppColors.secondary),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.statusColor(result.dispatchStatus).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          result.dispatchStatus.toUpperCase(),
                          style: AppTextStyles.labelSmall(color: AppColors.statusColor(result.dispatchStatus)),
                        ),
                      ),
                    ],
                  ),
                  if (showWarning) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.warning.withValues(alpha: 0.2)),
                      ),
                      child: Text(
                        _rawFlowWarning!,
                        style: AppTextStyles.bodySmall(color: AppColors.warning),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    result.applicantName ?? 'Muhammad Ali',
                    style: AppTextStyles.heading3(color: AppColors.textPrimary),
                  ),
                  Text(
                    result.locationNormalized ?? 'Karachi',
                    style: AppTextStyles.bodyMedium(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  const Divider(color: AppColors.border),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _buildSummaryKPI(
                        'Severity Score',
                        result.severityScore != null ? '${result.severityScore}/10.0' : 'N/A',
                        AppColors.severityColor(result.severityLevel),
                      ),
                      _buildSummaryKPI(
                        'Urgency Shift',
                        result.severityLevel ?? 'LOW',
                        AppColors.severityColor(result.severityLevel),
                      ),
                    ],
                  ),
                  if (result.volunteerAssigned != null && result.volunteerAssigned!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Divider(color: AppColors.border),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.person_outline, size: 16, color: AppColors.primaryAccent),
                        const SizedBox(width: 8),
                        Text(
                          'Volunteer Assigned: ',
                          style: AppTextStyles.bodySmall(color: AppColors.textMuted),
                        ),
                        Text(
                          result.volunteerAssigned!,
                          style: AppTextStyles.bodyMedium(color: AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                  if (result.smsDraft != null && result.smsDraft!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Divider(color: AppColors.border),
                    const SizedBox(height: 12),
                    Text(
                      'SMS Sent to Applicant:',
                      style: AppTextStyles.bodySmall(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        result.smsDraft!,
                        style: AppTextStyles.monospace(color: AppColors.textPrimary, fontSize: 11),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _isSimulatingPipeline = false;
                        _textController.clear();
                        _rawFlowWarning = null;
                        _rawFlowError = null;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text('Submit Another', style: TextStyle(color: AppColors.textPrimary)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _isSimulatingPipeline = false;
                        _rawFlowWarning = null;
                        _rawFlowError = null;
                      });
                      Provider.of<CasesProvider>(context, listen: false).fetchCases(refresh: true);
                    },
                    child: const Text('View Cases Feed'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  Widget _buildSummaryKPI(String label, String val, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.bodySmall(color: AppColors.textMuted)),
          const SizedBox(height: 2),
          Text(val, style: AppTextStyles.labelMedium(color: color).copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildSpreadsheetUI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Batch Spreadsheet Ingestion',
            style: AppTextStyles.heading3(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            'Select CSV or XLSX sheets containing batch applications to trigger parallel multi-agent triage logs.',
            style: AppTextStyles.bodySmall(color: AppColors.textMuted),
          ),
          const SizedBox(height: 20),

          // File picker box
          GestureDetector(
            onTap: _isUploadingSpreadsheet ? null : _pickSpreadsheet,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _spreadsheetName != null ? AppColors.primaryAccent : AppColors.border,
                  width: 1.5,
                  style: BorderStyle.solid,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    _spreadsheetName != null ? Icons.description_outlined : Icons.cloud_upload_outlined,
                    color: _spreadsheetName != null ? AppColors.primaryAccent : AppColors.textMuted,
                    size: 40,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _spreadsheetName ?? 'Click to select Excel/CSV file',
                    style: AppTextStyles.labelMedium(
                      color: _spreadsheetName != null ? AppColors.primaryAccent : AppColors.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Supports files up to 10MB',
                    style: AppTextStyles.bodySmall(color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Ingestion progress and summary
          if (_spreadsheetName != null) ...[
            Text('Processing Status', style: AppTextStyles.heading4(color: AppColors.textPrimary)),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: _totalRows == 0 ? 0 : (_processedRows + _flaggedRows + _failedRows) / _totalRows,
              backgroundColor: AppColors.border,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primaryAccent),
              minHeight: 8,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildIngestKPI('DISPATCHED', _processedRows.toString(), AppColors.primaryAccent),
                _buildIngestKPI('FLAGGED', _flaggedRows.toString(), AppColors.warning),
                _buildIngestKPI('FAILED', _failedRows.toString(), AppColors.critical),
              ],
            ),
            const SizedBox(height: 24),

            // Ingestion Streaming Logs
            Text('Ingestion Logs (Real-time)', style: AppTextStyles.heading4(color: AppColors.textPrimary)),
            const SizedBox(height: 12),
            Container(
              height: 200,
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: ListView.builder(
                itemCount: _spreadsheetLogs.length,
                itemBuilder: (context, index) {
                  final log = _spreadsheetLogs[index];
                  Color color = AppColors.textPrimary;
                  if (log.contains('DISPATCHED')) color = AppColors.primaryAccent;
                  if (log.contains('FLAGGED')) color = AppColors.warning;
                  if (log.contains('FAILED')) color = AppColors.critical;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Text(
                      log,
                      style: AppTextStyles.monospace(color: color, fontSize: 12),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildIngestKPI(String label, String value, Color color) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(value, style: AppTextStyles.heading3(color: color)),
            const SizedBox(height: 2),
            Text(label, style: AppTextStyles.labelSmall(color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }
}
