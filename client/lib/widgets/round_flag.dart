import 'package:fl_clash/common/string.dart';
import 'package:fl_clash/ui/fonts.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/typography.dart';

/// A country's flag cut to a disc, from the emoji font that comes with the app.
/// The warning sign that stands for mainland China's is shown whole instead.
class RoundFlag extends StatelessWidget {
  const RoundFlag({super.key, required this.country, required this.size});

  /// Twemoji draws a flag 26 high in its 36 square.
  static const _flagHeight = 26 / 36;
  static const _bleed = 1.06;

  /// Fits the corners of the warning sign inside the disc.
  static const _signScale = 0.62;

  /// Keeps the whole sun of the flag of the Republic of China, which flies in
  /// its corner, inside the disc.
  static const _cornerSun = Alignment(-0.66, -0.42);

  final String country;
  final double size;

  @override
  Widget build(BuildContext context) {
    final flag = country.countryFlagEmoji.nodeFlags;
    final emoji = flag == StringExtension.warningSign
        ? size * _signScale
        : size / _flagHeight * _bleed;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: ClipOval(
          child: OverflowBox(
            alignment: flag == 'TW'.countryFlagEmoji
                ? _cornerSun
                : Alignment.center,
            minWidth: 0,
            maxWidth: double.infinity,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Text(
              flag,
              textScaler: TextScaler.noScaling,
              style: AppTextStyle.custom(
                context,
                size: emoji,
                leading: emoji,
              ).copyWith(fontFamily: FontFamily.twEmoji.value),
            ),
          ),
        ),
      ),
    );
  }
}
