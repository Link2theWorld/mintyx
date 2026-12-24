import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/providers/ai_activity.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'parts.dart';

/// Far past what anyone reads along with.
const _most = 99;

Future<void> showAiLimits(BuildContext context) =>
    showFormSheet<void>(context: context, builder: (_) => const _LimitsForm());

class _LimitsForm extends ConsumerStatefulWidget {
  const _LimitsForm();

  @override
  ConsumerState<_LimitsForm> createState() => _LimitsFormState();
}

class _LimitsFormState extends ConsumerState<_LimitsForm> {
  late var _calm = ref.read(aiLimitsProvider).calm;
  late var _busy = ref.read(aiLimitsProvider).busy;

  void _save() {
    ref
        .read(appSettingProvider.notifier)
        .update(
          (state) => state.copyWith(aiCalmTalks: _calm, aiBusyTalks: _busy),
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return FormPage(
      title: l.aiLimits,
      onSave: _save,
      children: [
        generateSection(
          items: [
            FormRow(
              title: l.aiLimitUpTo(aiLevelName(l, AiLevel.calm)),
              trailing: _Counter(
                value: _calm,
                least: 1,
                most: _most - 1,
                // Each level keeps at least one number to itself.
                onChanged: (value) => setState(() {
                  _calm = value;
                  if (_busy <= value) _busy = value + 1;
                }),
              ),
            ),
            FormRow(
              title: l.aiLimitUpTo(aiLevelName(l, AiLevel.busy)),
              trailing: _Counter(
                value: _busy,
                least: _calm + 1,
                most: _most,
                onChanged: (value) => setState(() => _busy = value),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.value,
    required this.least,
    required this.most,
    required this.onChanged,
  });

  final int value;
  final int least;
  final int most;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const GlyphIcon(AppGlyphs.remove),
          tooltip: l.aiTalkCount(value - 1),
          onPressed: value > least ? () => onChanged(value - 1) : null,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 52),
          child: Text(
            l.aiTalkCount(value),
            textAlign: TextAlign.center,
            style: AppTextStyle.headline.of(context),
          ),
        ),
        IconButton(
          icon: const GlyphIcon(AppGlyphs.add),
          tooltip: l.aiTalkCount(value + 1),
          onPressed: value < most ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
