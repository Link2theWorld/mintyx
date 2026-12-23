import 'package:fl_clash/models/models.dart';

enum PanelProcessSort { name, cpu, memory }

typedef PanelProcessId = (int pid, int started);

/// A line of the process table: one process, or every thread of the kernel.
class PanelProcessRow {
  const PanelProcessRow({
    required this.process,
    required this.cpu,
    this.tasks = 0,
  });

  final PanelHostProcess process;

  /// Its share of the whole server, in percent: the lines add up to it.
  final double cpu;

  /// How many kernel threads the line stands for; 0 for a process.
  final int tasks;

  int get memory => process.memory;

  PanelProcessId get id => (process.pid, process.started);
}

List<PanelProcessRow> panelProcessRows(
  List<PanelHostProcess> processes, {
  required int cores,
}) {
  final rows = <PanelProcessRow>[];
  var tasks = 0;
  var kernelCpu = 0.0;
  for (final process in processes) {
    final cpu = process.cpuPercent / cores;
    if (process.role == 'system' && process.command.isEmpty) {
      tasks++;
      kernelCpu += cpu;
    } else {
      rows.add(PanelProcessRow(process: process, cpu: cpu));
    }
  }
  if (tasks > 0) {
    rows.add(
      PanelProcessRow(
        process: const PanelHostProcess(pid: 0, role: 'system'),
        cpu: kernelCpu,
        tasks: tasks,
      ),
    );
  }
  return rows;
}

/// How far a reading has to pass the one above before the two trade places.
const _cpuMargin = 0.5;
const _memoryMargin = 8 << 20;

/// [rows] by [sort]. Given the order they stood in [before], a row only moves
/// once it is clearly past its neighbour, or not at all while [held], so the
/// table does not shuffle under the pointer at every reading.
List<PanelProcessRow> panelOrderProcesses(
  List<PanelProcessRow> rows, {
  required PanelProcessSort sort,
  required bool descending,
  required String Function(PanelProcessRow row) titleOf,
  List<PanelProcessId> before = const [],
  bool held = false,
}) {
  final sign = descending ? 1 : -1;
  double score(PanelProcessRow row) =>
      sign * (sort == PanelProcessSort.cpu ? row.cpu : row.memory.toDouble());
  int compare(PanelProcessRow a, PanelProcessRow b) {
    if (sort == PanelProcessSort.name) {
      final byTitle = titleOf(
        a,
      ).toLowerCase().compareTo(titleOf(b).toLowerCase());
      if (byTitle != 0) {
        return -sign * byTitle;
      }
    } else {
      final byScore = score(b).compareTo(score(a));
      if (byScore != 0) {
        return byScore;
      }
    }
    final byMemory = b.memory.compareTo(a.memory);
    return byMemory != 0 ? byMemory : a.process.pid.compareTo(b.process.pid);
  }

  if (before.isEmpty || (sort == PanelProcessSort.name && !held)) {
    return [...rows]..sort(compare);
  }
  final arrived = {for (final row in rows) row.id: row};
  final ordered = [for (final id in before) ?arrived.remove(id)];
  ordered.addAll(arrived.values.toList()..sort(compare));
  if (held) {
    return ordered;
  }
  final margin = sort == PanelProcessSort.cpu ? _cpuMargin : _memoryMargin;
  for (var index = 1; index < ordered.length; index++) {
    final row = ordered[index];
    var place = index;
    while (place > 0 && score(row) > score(ordered[place - 1]) + margin) {
      ordered[place] = ordered[place - 1];
      place--;
    }
    ordered[place] = row;
  }
  return ordered;
}
