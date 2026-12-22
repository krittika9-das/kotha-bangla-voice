import 'package:flutter/material.dart';
import '../core/bangla_formatter.dart';
import '../core/theme.dart';
import '../data/models/task_item.dart';
import 'waveform_indicator.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.isPlaying,
    required this.onTapEdit,
    required this.onToggleDone,
    required this.onPlayVoice,
  });

  final TaskItem task;
  final bool isPlaying;
  final VoidCallback onTapEdit;
  final VoidCallback onToggleDone;
  final VoidCallback onPlayVoice;

  @override
  Widget build(BuildContext context) {
    final colors = context.kothaColors;
    final isDone = task.status == TaskStatus.completed;

    return Card(
      child: InkWell(
        onTap: onTapEdit,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.indigoSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            BanglaFormatter.formatTime12h(task.hour, task.minute),
                            style: KothaTheme.tabular(
                              const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E1B4B),
                              ),
                            ),
                          ),
                        ),
                        Text(
                          task.repeatMode.label,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      task.title,
                      style: KothaTheme.bengali(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDone
                            ? const Color(0xFF64748B)
                            : const Color(0xFF0F172A),
                      ).copyWith(
                        decoration: isDone ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isDone
                          ? 'Completed'
                          : '${task.isEnabled ? "Voice Active" : "Paused"}'
                              '${task.repeatTwice ? " • 2x Repeat" : ""}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: onToggleDone,
                tooltip: isDone ? 'Mark pending' : 'Mark done',
                icon: Icon(
                  isDone
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isDone
                      ? const Color(0xFF006A61)
                      : const Color(0xFF64748B),
                ),
              ),
              InkWell(
                onTap: onPlayVoice,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.tealSoft,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: WaveformIndicator(
                    active: isPlaying,
                    color: const Color(0xFF006A61),
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
