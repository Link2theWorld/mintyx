import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

final _chatGptSecurity = Uri.parse('https://chatgpt.com/#settings/Security');

const _terminalColor = Color(0xff1e1e1e);
const _terminalText = Color(0xff8e8e93);
const _terminalLink = Color(0xff64a8ff);

/// How to sign a coding agent in, as three pictured steps over the button that
/// starts it. Claude Code takes a code from the page to the terminal, Codex
/// the other way.
class PanelAgentSignIn extends StatelessWidget {
  const PanelAgentSignIn({
    super.key,
    required this.agentId,
    required this.waiting,
    required this.onSignIn,
  });

  final String agentId;

  /// Whether the sign-in already runs in the terminal.
  final bool waiting;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final codex = agentId == 'codex';
    final steps = [
      (
        text: l.panelAgentStepStart(l.panelAccountSignIn),
        picture: _ButtonPicture(label: l.panelAccountSignIn) as Widget,
      ),
      (
        text: l.panelAgentStepOpen,
        picture: const _Handover(
          from: _Terminal(content: _Content.link),
          to: _Page(content: _Content.account),
        ),
      ),
      (
        text: codex ? l.panelAgentStepEnter : l.panelAgentStepPaste,
        picture: codex
            ? const _Handover(
                from: _Terminal(content: _Content.code),
                to: _Page(content: _Content.code),
              )
            : const _Handover(
                from: _Page(content: _Content.code),
                to: _Terminal(content: _Content.code),
              ),
      ),
    ];
    return PanelBlock(
      title: l.panelAgentSignInTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (codex) const _DeviceCodeSwitch(),
          WidthBuilder(
            builder: (_, width) {
              final narrow = width < panelNarrowWidth - 64;
              final tiles = [
                for (final (index, step) in steps.indexed)
                  _Step(
                    number: index + 1,
                    text: step.text,
                    picture: step.picture,
                    done: waiting && index == 0,
                    current: waiting == (index > 0),
                    narrow: narrow,
                  ),
              ];
              return narrow
                  ? Column(spacing: 14, children: tiles)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        for (final tile in tiles) Expanded(child: tile),
                      ],
                    );
            },
          ),
          if (waiting)
            Row(
              spacing: 10,
              children: [
                const ActivityIndicator(size: 18),
                Expanded(
                  child: Text(
                    l.panelAgentWaiting,
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
                TonalButton(
                  size: TonalButtonSize.compact,
                  glyph: AppGlyphs.refresh,
                  label: l.retry,
                  onPressed: onSignIn,
                ),
              ],
            )
          else
            FilledButton.icon(
              style: ButtonStyle.from(minimumSize: const Size.fromHeight(52)),
              onPressed: onSignIn,
              icon: const GlyphIcon(AppGlyphs.account, fill: 1),
              label: Text(l.panelAccountSignIn),
            ),
        ],
      ),
    );
  }
}

/// Codex cannot sign in from a server until ChatGPT's own settings allow it.
class _DeviceCodeSwitch extends StatelessWidget {
  const _DeviceCodeSwitch();

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final muted = context.colorScheme.onSurfaceVariant;
    return Card(
      inert: true,
      radius: AppCorner.md,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(
              l.panelAgentDeviceCode,
              style: AppTextStyle.subheadline.of(context),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final place in [l.settings, l.panelAgentSecurity]) ...[
                  Text(place, style: DashboardText.label(context)),
                  GlyphIcon(AppGlyphs.chevronForward, size: 12, color: muted),
                ],
                Text(
                  l.panelAgentDeviceCodeSwitch,
                  style: DashboardText.label(
                    context,
                    color: context.colorScheme.onSurface,
                  ),
                ),
                const ExcludeSemantics(
                  child: IgnorePointer(
                    child: Switch(value: true, onChanged: _ignore),
                  ),
                ),
                TonalButton(
                  size: TonalButtonSize.compact,
                  glyph: AppGlyphs.openExternal,
                  label: l.panelAgentDeviceCodeOpen,
                  onPressed: () => unawaited(launchUrl(_chatGptSecurity)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static void _ignore(bool _) {}
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.text,
    required this.picture,
    required this.done,
    required this.current,
    required this.narrow,
  });

  final int number;
  final String text;
  final Widget picture;
  final bool done;
  final bool current;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final badge = SizedBox.square(
      dimension: 22,
      child: done
          ? GlyphIcon(
              AppGlyphs.checkCircle,
              fill: 1,
              size: 22,
              color: colorScheme.success,
            )
          : DecoratedBox(
              decoration: ShapeDecoration(
                color: current
                    ? colorScheme.primary
                    : SurfaceLevel.inset.colorOf(colorScheme),
                shape: AppShape.circle,
              ),
              child: Center(
                child: Text(
                  '$number',
                  style: AppTextStyle.caption1
                      .of(context, emphasized: true)
                      .copyWith(
                        color: current
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
    );
    final label = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        badge,
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(text, style: AppTextStyle.footnote.of(context)),
          ),
        ),
      ],
    );
    final frame = ExcludeSemantics(
      child: SizedBox(
        width: _Handover.width,
        height: _Screen.height,
        child: Center(child: picture),
      ),
    );
    return narrow
        ? Row(
            spacing: 12,
            children: [
              Expanded(child: label),
              frame,
            ],
          )
        : Column(
            spacing: 12,
            children: [
              Card(
                inert: true,
                radius: AppCorner.md,
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(child: frame),
                ),
              ),
              label,
            ],
          );
  }
}

class _ButtonPicture extends StatelessWidget {
  const _ButtonPicture({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.primary,
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption1
              .of(context, emphasized: true)
              .copyWith(color: colorScheme.onPrimary),
        ),
      ),
    );
  }
}

/// Two small screens with what is carried from one to the other between them.
class _Handover extends StatelessWidget {
  const _Handover({required this.from, required this.to});

  static const width = 2 * _Screen.width + 24;

  final Widget from;
  final Widget to;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        from,
        GlyphIcon(
          AppGlyphs.chevronForward,
          size: 14,
          color: context.colorScheme.onSurfaceVariant,
        ),
        to,
      ],
    );
  }
}

enum _Content { link, code, account }

class _Screen extends StatelessWidget {
  const _Screen({required this.color, required this.children});

  static const width = 52.0;
  static const height = 40.0;

  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: color, shape: AppShape.xs),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _Terminal extends StatelessWidget {
  const _Terminal({required this.content});

  final _Content content;

  @override
  Widget build(BuildContext context) {
    return _Screen(
      color: _terminalColor,
      children: [
        const _Line(width: 18, color: _terminalText),
        if (content == _Content.link)
          const _Line(width: 38, color: _terminalLink)
        else
          const _Code(color: _terminalLink),
        const _Line(width: 8, color: _terminalText),
      ],
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.content});

  final _Content content;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return _Screen(
      color: SurfaceLevel.inset.colorOf(colorScheme),
      children: [
        _Line(width: 40, color: colorScheme.outline),
        if (content == _Content.account)
          Center(
            child: GlyphIcon(
              AppGlyphs.account,
              fill: 1,
              size: 18,
              color: colorScheme.primary,
            ),
          )
        else ...[
          _Code(color: colorScheme.primary),
          _Line(width: 20, color: colorScheme.outline),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.width, required this.color});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 4,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: color, shape: AppShape.full),
      ),
    );
  }
}

class _Code extends StatelessWidget {
  const _Code({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 3,
      children: [
        for (var i = 0; i < 4; i++)
          SizedBox.square(
            dimension: 7,
            child: DecoratedBox(
              decoration: ShapeDecoration(color: color, shape: AppShape.xs),
            ),
          ),
      ],
    );
  }
}
