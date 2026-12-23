import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/vnstat_usage.dart';
import 'package:fl_clash/views/server_quota.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _gbPerTb = 1024;

class PanelTrafficPlanForm extends StatefulWidget {
  const PanelTrafficPlanForm({
    super.key,
    required this.serverId,
    required this.plan,
  });

  final String serverId;
  final PanelTrafficPlan? plan;

  @override
  State<PanelTrafficPlanForm> createState() => _PanelTrafficPlanFormState();
}

class _PanelTrafficPlanFormState extends State<PanelTrafficPlanForm> {
  /// Whole and half terabytes read better as such than in gigabytes.
  late var _terabytes = switch (widget.plan?.limitGb) {
    final limit? => limit >= _gbPerTb && limit * 100 % _gbPerTb == 0,
    null => true,
  };
  late final _limit = TextEditingController(
    text: switch (widget.plan?.limitGb) {
      final limit? => editableGb(_terabytes ? limit / _gbPerTb : limit),
      null => '',
    },
  );
  late final _resetDay = TextEditingController(
    text: '${widget.plan?.resetDay ?? 1}',
  );
  late var _uploadOnly = widget.plan?.uploadOnly ?? false;
  var _attempted = false;

  @override
  void dispose() {
    _limit.dispose();
    _resetDay.dispose();
    super.dispose();
  }

  Future<void> _store(PanelTrafficPlan? plan) async {
    await preferences.savePanelTrafficPlan(widget.serverId, plan?.toJson());
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    final limit = parseLimitGb(_limit.text);
    final resetDay = parseResetDay(_resetDay.text);
    if (limit == null || resetDay == null) {
      setState(() => _attempted = true);
      return;
    }
    await _store(
      PanelTrafficPlan(
        limitGb: _terabytes ? limit * _gbPerTb : limit,
        resetDay: resetDay,
        uploadOnly: _uploadOnly,
      ),
    );
  }

  void _edited(String _) {
    if (_attempted) {
      setState(() => _attempted = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final badLimit = _attempted && parseLimitGb(_limit.text) == null;
    final badDay = _attempted && parseResetDay(_resetDay.text) == null;
    return FormPage(
      title: l.panelTrafficPlan,
      onSave: _save,
      error: badLimit
          ? l.quotaLimitInvalid
          : badDay
          ? l.quotaResetDayInvalid
          : null,
      actions: [
        if (widget.plan != null)
          IconButtonData(
            glyph: AppGlyphs.delete,
            tooltip: l.delete,
            onPressed: () => _store(null),
          ),
      ],
      children: [
        generateSection(
          items: [
            FormRow(
              title: l.panelTrafficPlanSize,
              invalid: badLimit,
              trailing: FormRowTextField(
                controller: _limit,
                autofocus: widget.plan == null,
                hintText: '2',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                  LengthLimitingTextInputFormatter(9),
                ],
                onChanged: _edited,
                onFieldSubmitted: (_) => _save(),
              ),
            ),
            FormRow(
              title: l.panelTrafficPlanUnit,
              trailing: SegmentedControl<bool>(
                size: TonalButtonSize.compact,
                segments: const [(false, 'GB'), (true, 'TB')],
                value: _terabytes,
                onChanged: (value) => setState(() => _terabytes = value),
              ),
            ),
            FormRow(
              title: l.panelTrafficPlanResetDay,
              invalid: badDay,
              trailing: FormRowTextField(
                controller: _resetDay,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                onChanged: _edited,
                onFieldSubmitted: (_) => _save(),
              ),
            ),
            FormRow(
              title: l.panelTrafficPlanCounts,
              trailing: SegmentedControl<bool>(
                size: TonalButtonSize.compact,
                segments: [
                  (false, l.panelTrafficPlanBoth),
                  (true, l.panelTrafficPlanUpload),
                ],
                value: _uploadOnly,
                onChanged: (value) => setState(() => _uploadOnly = value),
              ),
            ),
          ],
          footer: l.panelTrafficPlanFormTip,
          last: true,
        ),
      ],
    );
  }
}
