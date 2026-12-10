import 'dart:convert';

import 'package:altme/app/shared/helper_functions/value_type_if_null.dart';
import 'package:altme/app/shared/launch_url/launch_url.dart';
import 'package:altme/app/shared/widget/base/claim_rows_scope.dart';
import 'package:altme/app/shared/widget/review/review_colors.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

class CredentialField extends StatelessWidget {
  const CredentialField({
    super.key,
    required this.value,
    required this.showVertically,
    this.title,
    this.titleColor,
    this.valueColor,
    this.padding = const EdgeInsets.all(8),
    this.type = 'string',
  });

  final String value;
  final String? title;
  final Color? titleColor;
  final Color? valueColor;
  final EdgeInsetsGeometry padding;
  final bool showVertically;
  final String type;

  @override
  Widget build(BuildContext context) {
    return HasDisplay(
      value: value,
      child: DisplayCredentialField(
        title: title,
        value: value,
        titleColor: titleColor,
        valueColor: valueColor,
        padding: padding,
        showVertically: showVertically,
        type: type,
      ),
    );
  }
}

class DisplayCredentialField extends StatelessWidget {
  const DisplayCredentialField({
    super.key,
    required this.title,
    required this.value,
    this.titleColor,
    this.valueColor,
    required this.padding,
    required this.showVertically,
    this.type = 'string',
  });

  final String? title;
  final String value;
  final Color? titleColor;
  final Color? valueColor;
  final EdgeInsetsGeometry padding;
  final bool showVertically;
  final String type;

  @override
  Widget build(BuildContext context) {
    if (ClaimRowsScope.of(context)) return _row(context);

    final textTheme = Theme.of(context).textTheme;

    final textSpan = TextSpan(
      text: showVertically ? title : '$title: ',
      style: textTheme.bodyMedium!.copyWith(
        color: titleColor,
        fontWeight: FontWeight.bold,
      ),
    );
    // A data: URI image (e.g. an mdoc portrait) is shown as a picture
    // whatever value_type the issuer metadata declares, if any.
    switch (valueTypeIfNull(value) ?? type) {
      case 'email':
        return Padding(
          padding: padding,
          child: SelectableText.rich(
            textAlign: TextAlign.left,
            TextSpan(
              children: <InlineSpan>[
                if (title != null) ...[
                  textSpan,
                  if (showVertically) const TextSpan(text: ' \n'),
                ],
                emailValue(textTheme, context),
              ],
            ),
          ),
        );
      case 'uri':
        return Padding(
          padding: padding,
          child: SelectableText.rich(
            textAlign: TextAlign.left,
            TextSpan(
              children: <InlineSpan>[
                if (title != null) ...[
                  textSpan,
                  if (showVertically) const TextSpan(text: ' \n'),
                ],
                uriValue(textTheme, context),
              ],
            ),
          ),
        );
      case 'image/png':
      case 'image/jpeg':
        late Widget image;
        try {
          if (value.startsWith('http')) {
            image = Image.network(value);
          } else {
            final base64Image = value.split(',').last;
            final byteImage = const Base64Decoder().convert(base64Image);
            image = Image.memory(byteImage);
          }
        } catch (e) {
          image = const SizedBox.shrink();
        }
        return Padding(
          padding: padding,
          child: Row(
            children: [
              if (title != null) ...[
                SelectableText.rich(
                  textAlign: TextAlign.left,
                  TextSpan(
                    children: <InlineSpan>[
                      textSpan,
                      if (showVertically) const TextSpan(text: ' \n'),
                    ],
                  ),
                ),
              ],
              Flexible(child: image),
            ],
          ),
        );
      case 'string':
      default:
        return Padding(
          padding: padding,
          child: SelectableText.rich(
            textAlign: TextAlign.left,
            TextSpan(
              children: <InlineSpan>[
                if (title != null) ...[
                  textSpan,
                  if (showVertically) const TextSpan(text: ' \n'),
                ],
                stringValue(textTheme, context),
              ],
            ),
          ),
        );
    }
  }

  /// The field as a row of a data card (see [ClaimRowsScope]): the title at
  /// the start, regular and grey, the value at the end, bold; a link or an
  /// email in the primary colour, still tappable; a picture in a 96 px box.
  Widget _row(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bold = theme.textTheme.bodyMedium!.copyWith(
      fontWeight: FontWeight.w700,
      color: colorScheme.onSurface,
    );
    final link = bold.copyWith(color: colorScheme.primary);

    final Widget valueWidget = switch (valueTypeIfNull(value) ?? type) {
      'email' => SelectableText.rich(
        textAlign: TextAlign.end,
        emailValue(theme.textTheme, context).copyWithStyle(link),
      ),
      'uri' => SelectableText.rich(
        textAlign: TextAlign.end,
        uriValue(theme.textTheme, context).copyWithStyle(link),
      ),
      'image/png' || 'image/jpeg' => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: SizedBox.square(dimension: 96, child: _image()),
      ),
      _ => SelectableText(value, textAlign: TextAlign.end, style: bold),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              if (title != null)
                Expanded(
                  child: Text(
                    // A label of its own, without the colon of an inline one.
                    title!.replaceFirst(RegExp(r'\s*:\s*$'), ''),
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              // Half the row each, the value against the end.
              Expanded(child: valueWidget),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: colorScheme.reviewBackground),
      ],
    );
  }

  Widget _image() {
    try {
      final image = value.startsWith('http')
          ? Image.network(value, fit: BoxFit.contain)
          : Image.memory(
              const Base64Decoder().convert(value.split(',').last),
              fit: BoxFit.contain,
            );
      return Align(alignment: AlignmentDirectional.centerEnd, child: image);
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  TextSpan stringValue(TextTheme textTheme, BuildContext context) {
    final span = TextSpan(
      text: value,
      style: textTheme.bodyMedium!.copyWith(color: valueColor),
    );
    return span;
  }

  TextSpan uriValue(TextTheme textTheme, BuildContext context) {
    final span = TextSpan(
      text: value,
      style: textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
      recognizer: TapGestureRecognizer()
        ..onTap = () async {
          await LaunchUrl.launch(value);
        },
    );
    return span;
  }

  TextSpan emailValue(TextTheme textTheme, BuildContext context) {
    final span = TextSpan(
      text: value,
      style: textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
      recognizer: TapGestureRecognizer()
        ..onTap = () async {
          await LaunchUrl.launch('mailto:$value');
        },
    );
    return span;
  }
}

class HasDisplay extends StatelessWidget {
  const HasDisplay({super.key, required this.value, required this.child});

  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (value != '') {
      return child;
    } else {
      return const SizedBox.shrink();
    }
  }
}

extension on TextSpan {
  /// This span with [style] instead of its own, its tap kept.
  TextSpan copyWithStyle(TextStyle style) =>
      TextSpan(text: text, style: style, recognizer: recognizer);
}
