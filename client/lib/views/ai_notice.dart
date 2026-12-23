import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

/// The home page's standing warning against AI apps on an Android phone; a
/// press gives the reasons.
class AiNotice extends StatelessWidget {
  const AiNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final danger = SkyColors.of(context).danger;
    return Semantics(
      button: true,
      label: appLocalizations.aiOnAndroid,
      excludeSemantics: true,
      child: PressSurface(
        fill: Color.alphaBlend(
          danger.withValues(alpha: 0.12),
          SkyColors.of(context).card,
        ),
        shape: AppShape.xl,
        look: PressLook.tint,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        onPressed: () => unawaited(
          dialogs.showAlert(
            message: TextSpan(text: appLocalizations.aiOnAndroidDesc),
          ),
        ),
        child: Row(
          spacing: 12,
          children: [
            GlyphIcon(AppGlyphs.warning, size: 22, color: danger),
            Expanded(
              child: Text(
                appLocalizations.aiOnAndroid,
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .copyWith(color: danger),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The same warning with its reasons, for the disclaimer.
class AiNoticeCard extends StatelessWidget {
  const AiNoticeCard({super.key});

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.errorContainer,
        shape: AppShape.xl,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            GlyphIcon(
              AppGlyphs.warning,
              size: 28,
              color: colorScheme.onErrorContainer,
            ),
            Expanded(
              child: Text(
                appLocalizations.aiOnAndroidDesc,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: colorScheme.onErrorContainer, height: 1.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
