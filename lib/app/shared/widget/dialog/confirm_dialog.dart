import 'package:altme/app/app.dart';
import 'package:altme/l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

class ConfirmDialog extends StatelessWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.content,
    this.yes,
    this.no,
    this.icon = IconStrings.cardReceive,
    this.dialogColor,
    this.bgColor,
    this.textColor,
    this.showNoButton = true,
    this.invertedCallToAction = false,
  });

  final String title;
  final String? subtitle;
  final Widget? content;
  final String? yes;
  final String? no;
  final Color? dialogColor;
  final Color? bgColor;
  final Color? textColor;
  final String icon;
  final bool showNoButton;
  final bool invertedCallToAction;

  static const _contentPadding = EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 15,
  );

  @override
  Widget build(BuildContext context) {
    final background =
        bgColor ?? Theme.of(context).colorScheme.surfaceContainerHighest;
    final textColor = this.textColor ?? Theme.of(context).colorScheme.onSurface;

    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      // The padding moves into the scroll view, so the scroll thumb sits in
      // the right margin instead of over the buttons.
      contentPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(25)),
      ),
      content: SizedBox(
        width:
            MediaQuery.of(context).size.shortestSide * 0.8 +
            _contentPadding.horizontal,
        child: _ScrollableBody(
          padding: _contentPadding,
          thumbColor: textColor.withValues(alpha: 0.4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                icon,
                width: 50,
                height: 50,
                color: textColor,
                fit: BoxFit.fill,
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.headlineMedium!.copyWith(color: textColor),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Sizes.spaceSmall),
              if (subtitle != null) ...[
                Text(
                  subtitle!,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge!.copyWith(color: textColor),
                  textAlign: TextAlign.center,
                ),
              ],
              if (content != null) ...[
                Padding(padding: const EdgeInsets.all(8), child: content),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (showNoButton) ...[
                    if (invertedCallToAction)
                      Expanded(
                        child: MyElevatedButton(
                          text: no ?? l10n.no,
                          verticalSpacing: 14,
                          fontSize: 15,
                          elevation: 0,
                          onPressed: () {
                            Navigator.of(context).pop(false);
                          },
                        ),
                      )
                    else
                      Expanded(
                        child: MyOutlinedButton(
                          text: no ?? l10n.no,
                          verticalSpacing: 14,
                          fontSize: 15,
                          elevation: 0,
                          onPressed: () {
                            Navigator.of(context).pop(false);
                          },
                        ),
                      ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: invertedCallToAction
                        ? MyOutlinedButton(
                            text: yes ?? l10n.yes,
                            verticalSpacing: 14,
                            fontSize: 15,
                            elevation: 0,
                            onPressed: () {
                              Navigator.of(context).pop(true);
                            },
                          )
                        : MyElevatedButton(
                            text: yes ?? l10n.yes,
                            verticalSpacing: 14,
                            fontSize: 15,
                            elevation: 0,
                            onPressed: () {
                              Navigator.of(context).pop(true);
                            },
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lets the dialog's text and buttons scroll when they are taller than the
/// screen allows (small phones such as the iPhone SE, large text), so the
/// buttons stay inside the dialog instead of overflowing below it, where a
/// tap lands on the barrier and dismisses the dialog. The thumb shows
/// whenever there is more to scroll to.
class _ScrollableBody extends StatefulWidget {
  const _ScrollableBody({
    required this.padding,
    required this.thumbColor,
    required this.child,
  });

  final EdgeInsets padding;
  final Color thumbColor;
  final Widget child;

  @override
  State<_ScrollableBody> createState() => _ScrollableBodyState();
}

class _ScrollableBodyState extends State<_ScrollableBody> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawScrollbar(
      controller: _controller,
      thumbVisibility: true,
      thickness: 4,
      radius: const Radius.circular(2),
      thumbColor: widget.thumbColor,
      // Keeps the thumb inside the right margin and clear of the rounded
      // corners.
      crossAxisMargin: 6,
      mainAxisMargin: 20,
      child: SingleChildScrollView(
        controller: _controller,
        padding: widget.padding,
        child: widget.child,
      ),
    );
  }
}
