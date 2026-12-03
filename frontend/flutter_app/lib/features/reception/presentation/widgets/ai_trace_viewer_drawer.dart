import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme_extension.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../data/models/ai_assessment_model.dart';

/// Configuration and UI metadata for the 5 humanitarian agents in RaahAI.
class AgentMetadata {
  const AgentMetadata({
    required this.name,
    required this.displayName,
    required this.roleDescription,
    required this.color,
    required this.icon,
  });

  final String name;
  final String displayName;
  final String roleDescription;
  final Color color;
  final IconData icon;

  static const List<AgentMetadata> pipelineAgents = [
    AgentMetadata(
      name: 'IntakeAgent',
      displayName: 'Intake Agent',
      roleDescription: 'Converts raw form/email/sheet submission into structured CaseObject',
      color: Color(0xFF2563EB), // Blue
      icon: Icons.move_to_inbox_rounded,
    ),
    AgentMetadata(
      name: 'ValidationAgent',
      displayName: 'Validation Agent',
      roleDescription: 'Integrity check, fraud signals, duplicate detection & field verification',
      color: Color(0xFF0D9488), // Teal
      icon: Icons.verified_user_rounded,
    ),
    AgentMetadata(
      name: 'SeverityImpactAgent',
      displayName: 'Severity & Impact Agent',
      roleDescription: 'Deterministic scoring & urgency estimation based on humanitarian metrics',
      color: Color(0xFFD97706), // Amber
      icon: Icons.bolt_rounded,
    ),
    AgentMetadata(
      name: 'ActionAgent',
      displayName: 'Action Generation Agent',
      roleDescription: 'Actionable NGO response strategy, resource requisition & volunteer profile',
      color: Color(0xFF6366F1), // Indigo
      icon: Icons.assignment_rounded,
    ),
    AgentMetadata(
      name: 'DispatchAgent',
      displayName: 'Dispatch Agent',
      roleDescription: 'Final execution engine: MCP Sheets logging, volunteer matching & SMS triggers',
      color: Color(0xFF059669), // Emerald Green
      icon: Icons.local_shipping_rounded,
    ),
  ];

  static AgentMetadata get(String name) {
    final normalized = name.replaceAll(' ', '').replaceAll('_', '').toLowerCase();
    for (final agent in pipelineAgents) {
      final targetNormalized = agent.name.toLowerCase();
      if (normalized.contains(targetNormalized) || targetNormalized.contains(normalized)) {
        return agent;
      }
    }
    // Generic fallback for custom/subagents
    return AgentMetadata(
      name: name,
      displayName: name,
      roleDescription: 'Humanitarian pipeline processing agent',
      color: const Color(0xFF64748B),
      icon: Icons.smart_toy_rounded,
    );
  }
}

/// A slide-in drawer / side-sheet displaying the comprehensive multi-agent execution traces.
/// Gives administrative staff and case officers clear observability into:
/// 1. Intake Agent
/// 2. Validation Agent
/// 3. Severity & Impact Agent
/// 4. Action Generation Agent
/// 5. Dispatch Agent
class AiTraceViewerDrawer extends StatefulWidget {
  const AiTraceViewerDrawer({
    super.key,
    required this.traces,
    this.aiAssessment,
    this.onClose,
  });

  final List<AgentTrace> traces;
  final AiAssessment? aiAssessment;
  final VoidCallback? onClose;

  @override
  State<AiTraceViewerDrawer> createState() => _AiTraceViewerDrawerState();
}

class _AiTraceViewerDrawerState extends State<AiTraceViewerDrawer> {
  final Set<int> _expandedTraces = {};
  String _filterAgent = 'ALL';

  @override
  void initState() {
    super.initState();
    // Expand all traces by default for immediate full observability
    for (var i = 0; i < widget.traces.length; i++) {
      _expandedTraces.add(i);
    }
  }

  void _toggleExpand(int index) {
    setState(() {
      if (_expandedTraces.contains(index)) {
        _expandedTraces.remove(index);
      } else {
        _expandedTraces.add(index);
      }
    });
  }

  void _expandAll() {
    setState(() {
      for (var i = 0; i < widget.traces.length; i++) {
        _expandedTraces.add(i);
      }
    });
  }

  void _collapseAll() {
    setState(() {
      _expandedTraces.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final drawerWidth = width > 700 ? 560.0 : width * 0.90;

    final filteredTraces = _filterAgent == 'ALL'
        ? widget.traces
        : widget.traces.where((t) {
            final meta = AgentMetadata.get(t.agentName);
            return meta.name == _filterAgent;
          }).toList();

    return Drawer(
      width: drawerWidth,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drawer Header
            _buildHeader(context),

            // Pipeline Progress Ribbon
            _buildPipelineProgressRibbon(context),

            // Filter & Quick Actions Bar
            _buildFilterAndActionsBar(context),

            const Divider(height: 1),

            // Traces List or Empty State
            Expanded(
              child: filteredTraces.isEmpty
                  ? _buildEmptyState(context)
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      itemCount: filteredTraces.length,
                      itemBuilder: (context, index) {
                        final trace = filteredTraces[index];
                        final isExpanded = _expandedTraces.contains(index);
                        return _buildTraceCard(
                          context: context,
                          trace: trace,
                          stepIndex: index + 1,
                          totalSteps: filteredTraces.length,
                          isExpanded: isExpanded,
                          onToggleExpand: () => _toggleExpand(index),
                        );
                      },
                    ),
            ),

            // Drawer Footer summary
            _buildFooter(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final ai = widget.aiAssessment;
    final status = ai?.pipelineStatus.toUpperCase() ?? 'COMPLETED';

    Color statusColor;
    IconData statusIcon;
    if (status.contains('FAIL') || status.contains('ERROR')) {
      statusColor = Colors.red;
      statusIcon = Icons.error_outline_rounded;
    } else if (status.contains('RUN') || status.contains('PROGRESS') || status.contains('PROC')) {
      statusColor = Colors.amber.shade800;
      statusIcon = Icons.sync_rounded;
    } else {
      statusColor = const Color(0xFF059669); // Emerald
      statusIcon = Icons.check_circle_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: appTheme.borderColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: appTheme.aiAccent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: appTheme.aiAccent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI Decision Traces',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'Autonomous multi-agent execution pipeline',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color?.withOpacity(0.7),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Close trace viewer',
                onPressed: widget.onClose ?? () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Status Chips & Meta
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Pipeline Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: statusColor.withOpacity(0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 14, color: statusColor),
                    const SizedBox(width: 5),
                    Text(
                      status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),

              // Pipeline Stage
              if (ai?.pipelineStage != null && ai!.pipelineStage.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: appTheme.borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.layers_outlined,
                        size: 13,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Stage: ${ai.pipelineStage}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),

              // Gemini Calls Count
              if (ai != null && ai.geminiCallsCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.purple.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.psychology_outlined, size: 13, color: Colors.purple),
                      const SizedBox(width: 4),
                      Text(
                        '${ai.geminiCallsCount} LLM Calls',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.purple,
                        ),
                      ),
                    ],
                  ),
                ),

              // Total Recorded Steps
              Text(
                '${widget.traces.length} step${widget.traces.length == 1 ? '' : 's'} logged',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  color: theme.textTheme.bodySmall?.color?.withOpacity(0.6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPipelineProgressRibbon(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    // Check which of the 5 canonical agents have run
    final executedAgents = widget.traces.map((t) => AgentMetadata.get(t.agentName).name).toSet();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.3),
        border: Border(bottom: BorderSide(color: appTheme.borderColor.withOpacity(0.6))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '5-AGENT HUMANITARIAN PIPELINE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: theme.textTheme.bodySmall?.color?.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: AgentMetadata.pipelineAgents.asMap().entries.map((entry) {
                final idx = entry.key;
                final agent = entry.value;
                final isDone = executedAgents.contains(agent.name);
                final isLast = idx == AgentMetadata.pipelineAgents.length - 1;

                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDone ? agent.color.withOpacity(0.15) : theme.disabledColor.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDone ? agent.color.withOpacity(0.6) : Colors.transparent,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isDone ? Icons.check_circle_rounded : agent.icon,
                            size: 13,
                            color: isDone ? agent.color : theme.disabledColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            agent.displayName.split(' ').first, // e.g. Intake, Validation, Severity, Action, Dispatch
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isDone ? FontWeight.w700 : FontWeight.w500,
                              color: isDone ? agent.color : theme.disabledColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isLast) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 12,
                          color: isDone ? agent.color.withOpacity(0.6) : theme.disabledColor.withOpacity(0.4),
                        ),
                      ),
                    ],
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterAndActionsBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          // Filter Dropdown
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('ALL', 'All Agents'),
                  ...AgentMetadata.pipelineAgents.map((a) {
                    final hasTrace = widget.traces.any((t) => AgentMetadata.get(t.agentName).name == a.name);
                    if (!hasTrace && widget.traces.isNotEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _buildFilterChip(a.name, a.displayName.split(' ').first),
                    );
                  }),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Expand / Collapse toggle
          IconButton(
            icon: Icon(
              _expandedTraces.length == widget.traces.length
                  ? Icons.unfold_less_rounded
                  : Icons.unfold_more_rounded,
              size: 20,
            ),
            tooltip: _expandedTraces.length == widget.traces.length ? 'Collapse all' : 'Expand all',
            onPressed: () {
              if (_expandedTraces.length == widget.traces.length) {
                _collapseAll();
              } else {
                _expandAll();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _filterAgent == value;

    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _filterAgent = value;
          });
        }
      },
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  Widget _buildTraceCard({
    required BuildContext context,
    required AgentTrace trace,
    required int stepIndex,
    required int totalSteps,
    required bool isExpanded,
    required VoidCallback onToggleExpand,
  }) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final meta = AgentMetadata.get(trace.agentName);
    final isFailure = trace.action.toLowerCase().contains('fail') ||
        trace.action.toLowerCase().contains('reject') ||
        trace.action.toLowerCase().contains('error');

    final dateFormat = DateFormat('hh:mm:ss a');
    final formattedTime = trace.createdAt != null ? dateFormat.format(trace.createdAt!) : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isFailure
              ? Colors.red.withOpacity(0.4)
              : isExpanded
                  ? meta.color.withOpacity(0.35)
                  : appTheme.borderColor,
          width: isExpanded ? 1.5 : 1.0,
        ),
        boxShadow: appTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Trace Card Header (Clickable for expand/collapse)
          InkWell(
            onTap: onToggleExpand,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Step avatar with agent icon
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: meta.color.withOpacity(0.12),
                      shape: BoxShape.circle,
                      border: Border.all(color: meta.color.withOpacity(0.4)),
                    ),
                    child: Center(
                      child: Icon(meta.icon, size: 20, color: meta.color),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Agent Name, Action, Run badge
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              meta.displayName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: meta.color.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Run #${trace.runNumber}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: meta.color,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isFailure
                                    ? appTheme.statusObjectionRaised.withOpacity(0.12)
                                    : theme.dividerColor.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                trace.action,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: isFailure ? Colors.red : theme.textTheme.bodySmall?.color,
                                ),
                              ),
                            ),
                            if (formattedTime != null) ...[
                              const SizedBox(width: 6),
                              Text(
                                '• $formattedTime',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10.5,
                                  color: theme.textTheme.labelSmall?.color?.withOpacity(0.6),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Expand arrow
                  Icon(
                    isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    color: theme.disabledColor,
                  ),
                ],
              ),
            ),
          ),

          // Expanded Details Body
          if (isExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Agent Role Description Tip
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: meta.color.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded, size: 14, color: meta.color),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            meta.roleDescription,
                            style: TextStyle(
                              fontSize: 11,
                              color: meta.color.withOpacity(0.9),
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Reasoning Section
                  if (trace.reasoning.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.psychology_outlined,
                          size: 14,
                          color: theme.textTheme.labelSmall?.color?.withOpacity(0.7),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Agent Reasoning Narrative',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.35),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: appTheme.borderColor.withOpacity(0.8)),
                      ),
                      child: SelectableText(
                        trace.reasoning,
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.45,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Output Summary Section
                  if (trace.outputSummary.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.output_rounded,
                          size: 14,
                          color: theme.textTheme.labelSmall?.color?.withOpacity(0.7),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Output Summary',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: meta.color.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: meta.color.withOpacity(0.15)),
                      ),
                      child: SelectableText(
                        trace.outputSummary,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: theme.textTheme.bodyMedium?.color,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Tool Calls Section
                  if (trace.toolCalls.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.build_circle_outlined,
                          size: 14,
                          color: theme.textTheme.labelSmall?.color?.withOpacity(0.7),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'MCP Tool Calls Executed (${trace.toolCalls.length})',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: trace.toolCalls.map((tool) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: appTheme.borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.code_rounded, size: 11, color: Colors.blueGrey),
                              const SizedBox(width: 4),
                              Text(
                                tool,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: EmptyState(
          icon: Icons.history_edu_rounded,
          title: 'No Execution Traces Found',
          message:
              'No multi-agent execution traces have been recorded for this case yet, or they do not match the current agent filter.',
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: appTheme.borderColor)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 14, color: theme.disabledColor),
              const SizedBox(width: 4),
              Text(
                'RaahAI Constitution V1 • Strict JSON',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: theme.disabledColor,
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: widget.onClose ?? () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
