import 'dart:convert';

import 'package:altme/app/shared/constants/parameters.dart';
import 'package:altme/app/shared/extension/iterable_extension.dart';
import 'package:altme/app/shared/helper_functions/value_type_if_null.dart';
import 'package:altme/app/shared/widget/base/claim_rows_scope.dart';
import 'package:altme/app/shared/widget/base/credential_field.dart';
import 'package:altme/app/shared/widget/transparent_ink_well.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/lang/cubit/lang_cubit.dart';
import 'package:altme/selective_disclosure/selective_disclosure.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class DisplaySelectiveDisclosure extends StatelessWidget {
  const DisplaySelectiveDisclosure({
    super.key,
    required this.credentialModel,
    required this.showVertically,
    this.claims,
    this.onPressed,
    this.selectiveDisclosureState,
    this.parentKeyId,
    this.hidePortrait = false,
  });

  final CredentialModel credentialModel;
  final bool showVertically;
  final Map<String, dynamic>? claims;
  final void Function(String?, String, String?, String?)? onPressed;
  final SelectiveDisclosureState? selectiveDisclosureState;
  final String? parentKeyId;

  /// Whether the portrait, shown on the card, is left out.
  final bool hidePortrait;

  @override
  Widget build(BuildContext context) {
    final languageCode = context.read<LangCubit>().state.locale.languageCode;
    final limitDisclosure = selectiveDisclosureState?.limitDisclosure ?? '';
    final filters = selectiveDisclosureState?.filters ?? {};

    final mapToDisplay = SelectiveDisclosureDisplayMap(
      credentialModel: credentialModel,
      claims: claims,
      isPresentation: selectiveDisclosureState != null,
      languageCode: languageCode,
      limitDisclosure: limitDisclosure,
      filters: filters,
      selectedClaimsKeyIds:
          selectiveDisclosureState?.selectedClaimsKeyIds ?? [],
      onPressed: onPressed,
      hiddenClaim: hidePortrait
          ? SelectiveDisclosure(credentialModel).portrait
          : null,
      displayMode: context
          .read<ProfileCubit>()
          .state
          .model
          .profileSetting
          .selfSovereignIdentityOptions
          .customOidc4vcProfile
          .displayMode,
    ).buildMap;

    final List<Widget> listOfClaims = mapToDisplay.entries.map((
      MapEntry<String, dynamic> map,
    ) {
      return DisplaySelectiveDisclosureValue(
        onPressed: onPressed,
        showVertically: showVertically,
        disclosure: {map.key: map.value},
      );
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: listOfClaims,
    );
  }
}

class DisplaySelectiveDisclosureValue extends StatelessWidget {
  const DisplaySelectiveDisclosureValue({
    super.key,
    required this.disclosure,
    required this.showVertically,
    required this.onPressed,
  });
  final Map<String, dynamic> disclosure;
  final bool showVertically;
  final void Function(String?, String, String?, String?)? onPressed;

  @override
  Widget build(BuildContext context) {
    final rows = ClaimRowsScope.of(context);
    final List<Widget> widgetList = [];
    for (final element in disclosure.entries) {
      // In a card of rows, a labelled group whose entries have no label of
      // their own (e.g. place_of_birth.locality) is one row: the group's
      // label, then its values.
      if (rows &&
          element.value is Map<String, dynamic> &&
          element.value['hasCheckbox'] != true &&
          !element.key.startsWith(Parameters.doNotDisplayMe)) {
        // The entries are under 'value', or, for a group, the map itself.
        final group = element.value['value'] ?? element.value;
        if (_unlabelledValues(group) case final values?) {
          widgetList.add(
            CredentialField(
              title: element.key,
              value: values.join('\n'),
              showVertically: showVertically,
            ),
          );
          continue;
        }
      }
      // Under a heading that is not shown, as an mdoc's name space, the
      // rows of a card are not indented.
      final indent = rows && element.key.startsWith(Parameters.doNotDisplayMe)
          ? 0.0
          : 8.0;
      if (element.value is Map<String, dynamic>) {
        if (element.value['value'] is Map<String, dynamic>) {
          widgetList.add(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DisclosureTitle(element: element, onPressed: onPressed),
                Padding(
                  padding: EdgeInsets.only(left: indent),
                  child: DisplaySelectiveDisclosureValue(
                    onPressed: onPressed,
                    showVertically: showVertically,
                    disclosure: element.value['value'] as Map<String, dynamic>,
                  ),
                ),
              ],
            ),
          );
          continue;
        }
        if (element.value['value'] is String ||
            element.value['value'] is bool ||
            element.value['value'] is num) {
          widgetList.add(
            DisclosureLine(
              onPressed: onPressed,
              elementKey: element.key,
              elementValue: element.value,
              showVertically: showVertically,
            ),
          );
          continue;
        }
        if (element.value['value'] == null) {
          widgetList.add(
            Padding(
              padding:
                  (element.key.startsWith(Parameters.doNotDisplayMe) &&
                      element.value['hasCheckbox'] != true)
                  ? EdgeInsets.zero
                  : const EdgeInsets.only(top: 8),
              child: Column(
                children: [
                  DisclosureTitle(element: element, onPressed: onPressed),
                  Padding(
                    padding: EdgeInsets.only(left: indent),
                    child: DisplaySelectiveDisclosureValue(
                      onPressed: onPressed,
                      showVertically: showVertically,
                      disclosure: element.value as Map<String, dynamic>,
                    ),
                  ),
                ],
              ),
            ),
          );
          continue;
        }
        if (element.value['value'] is List) {
          final List<Widget> nestedList = [];
          for (final nestedListElement in element.value['value'] as List) {
            nestedList.add(
              DisclosureLine(
                onPressed: onPressed,
                elementKey: null,
                elementValue: nestedListElement,
                showVertically: showVertically,
              ),
            );
          }
          widgetList.add(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DisclosureTitle(element: element, onPressed: onPressed),
                Padding(
                  padding: EdgeInsets.only(left: indent),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: nestedList,
                  ),
                ),
              ],
            ),
          );
          continue;
        }
      }
      if (element.value is String ||
          element.value is num ||
          element.value is bool) {
        widgetList.add(
          CredentialField(
            padding: const EdgeInsets.only(top: 8),
            title: element.key,
            value: element.value.toString(),
            titleColor: Theme.of(context).colorScheme.onSurface,
            valueColor: Theme.of(context).colorScheme.onSurface,
            showVertically: showVertically,
          ),
        );
        continue;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgetList,
    );
  }

  /// The values of [group] when none of its entries has a label of its own
  /// and each holds a plain value (a map of entries, or a list of them),
  /// else `null`.
  static List<String>? _unlabelledValues(Object? group) {
    final Iterable<MapEntry<String?, Object?>> entries = switch (group) {
      final Map<String, dynamic> map => map.entries,
      final List<dynamic> list => [
        for (final item in list) MapEntry<String?, Object?>(null, item),
      ],
      _ => const [],
    };
    final values = <String>[];
    for (final entry in entries) {
      final key = entry.key;
      if (key != null && !key.startsWith(Parameters.doNotDisplayMe)) {
        return null;
      }
      final value = switch (entry.value) {
        final Map<String, dynamic> map => map['value'],
        final other => other,
      };
      if (value is! String && value is! num && value is! bool) return null;
      values.add(value.toString());
    }
    return values.isEmpty ? null : values;
  }
}

class DisclosureTitle extends StatelessWidget {
  const DisclosureTitle({super.key, required this.element, this.onPressed});
  final void Function(String?, String, String?, String?)? onPressed;
  final MapEntry<String, dynamic> element;

  @override
  Widget build(BuildContext context) {
    if (element.key.startsWith(Parameters.doNotDisplayMe) &&
        element.value['hasCheckbox'] != true) {
      return const SizedBox();
    }
    final title = TransparentInkWell(
      onTap: () {
        if (element.value['hasCheckbox'] != true ||
            element.value['isCompulsary'] == true) {
          return;
        }
        final cubit = context.read<SelectiveDisclosureCubit>();

        final isParentSelected = cubit.isSelectedDisclosure(
          element.value['claimKey'].toString(),
          element.value['sd']?.toString(),
        );
        onPressed?.call(
          element.value['mapKey'].toString(),
          element.value['claimKey'].toString(),
          element.value['threeDotValue']?.toString(),
          element.value['sd']?.toString(),
        );
        final cascade = element.value['value'];
        // For each element of cascade Map, if 'hasCheckbox' is true and
        //'isCompulsary' is false, call onPressed
        cascadeCheckBoxes(
          cascade: cascade,
          cubit: cubit,
          isParentSelected: isParentSelected,
        );
      },
      child: Row(
        children: [
          Text(
            displayKeyValueFromMap(element.key),
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              // In a card of rows, labels are regular: a group heading too.
              fontWeight: ClaimRowsScope.of(context)
                  ? FontWeight.normal
                  : FontWeight.bold,
            ),
          ),
          const Spacer(),
          if (element.value['hasCheckbox'] == true &&
              element.value['isCompulsary'] == false) ...[
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child:
                  BlocBuilder<
                    SelectiveDisclosureCubit,
                    SelectiveDisclosureState
                  >(
                    builder: (context, state) {
                      final selectedKeyId = state.selectedClaimsKeyIds
                          .firstWhereOrNull(
                            (ele) =>
                                ele.keyId ==
                                // ignore: lines_longer_than_80_chars
                                '${element.value["claimKey"]}#${element.value["sd"]}',
                          );

                      return Center(
                        child: Icon(
                          (selectedKeyId != null && selectedKeyId.isSelected)
                              ? Icons.check_box
                              : Icons.check_box_outline_blank,
                          size: 25,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      );
                    },
                  ),
            ),
          ],
        ],
      ),
    );
    // In a card of rows, a heading leaves room under the row above.
    return ClaimRowsScope.of(context)
        ? Padding(padding: const EdgeInsets.only(top: 12), child: title)
        : title;
  }

  void cascadeCheckBoxes({
    required dynamic cascade,
    required SelectiveDisclosureCubit cubit,
    required bool isParentSelected,
  }) {
    if (cascade is Map<String, dynamic>) {
      for (final entry in cascade.entries) {
        final isEntrySelected = cubit.isSelectedDisclosure(
          entry.value['claimKey'].toString(),
          entry.value['sd']?.toString(),
        );
        if (entry.value['hasCheckbox'] == true &&
            entry.value['isCompulsary'] == false &&
            isEntrySelected == isParentSelected) {
          onPressed?.call(
            entry.value['mapKey'].toString(),
            entry.value['claimKey'].toString(),
            entry.value['threeDotValue']?.toString(),
            entry.value['sd']?.toString(),
          );
        }
        if (entry.value['value'] is Map<String, dynamic>) {
          cascadeCheckBoxes(
            cascade: entry.value['value'],
            cubit: cubit,
            isParentSelected: isParentSelected,
          );
        }
      }
    }
  }
}

String displayKeyValueFromMap(String key) =>
    key.startsWith(Parameters.doNotDisplayMe) ? '' : key;

class DisclosureLine extends StatelessWidget {
  const DisclosureLine({
    super.key,
    required this.onPressed,
    required this.showVertically,
    this.elementKey,
    required this.elementValue,
  });

  final void Function(String?, String, String?, String?)? onPressed;
  final bool showVertically;
  final String? elementKey;
  final dynamic elementValue;

  @override
  Widget build(BuildContext context) {
    String? title = elementKey;
    if (title != null) {
      title = title.startsWith(Parameters.doNotDisplayMe) ? null : title;
    }
    late String value;

    if (elementValue['value'] is Map<String, dynamic>) {
      value = jsonEncode(elementValue['value']);
    } else {
      value = elementValue['value'].toString();
    }
    late String type;
    if (elementValue['type'].toString() == 'null') {
      type = valueTypeIfNull(value) ?? 'string';
    } else {
      type = elementValue['type'].toString();
    }
    return TransparentInkWell(
      onTap: () {
        if (elementValue['hasCheckbox'] != true ||
            elementValue['isCompulsary'] == true) {
          return;
        }

        onPressed?.call(
          elementValue['mapKey'].toString(),
          elementValue['claimKey'].toString(),
          elementValue['threeDotValue']?.toString(),
          elementValue['sd']?.toString(),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: CredentialField(
              padding: const EdgeInsets.only(top: 8),
              title: title,
              value: value,
              titleColor: Theme.of(context).colorScheme.onSurface,
              valueColor: Theme.of(context).colorScheme.onSurface,
              showVertically: showVertically,
              type: type,
            ),
          ),
          if (elementValue['hasCheckbox'] == true &&
              elementValue['isCompulsary'] == false) ...[
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child:
                  BlocBuilder<
                    SelectiveDisclosureCubit,
                    SelectiveDisclosureState
                  >(
                    builder: (context, state) {
                      final selectedKeyId = state.selectedClaimsKeyIds
                          .firstWhereOrNull(
                            (ele) =>
                                ele.keyId ==
                                // ignore: lines_longer_than_80_chars
                                '${elementValue["claimKey"]}#${elementValue["sd"]}',
                          );

                      return Center(
                        child: Icon(
                          (selectedKeyId != null && selectedKeyId.isSelected)
                              ? Icons.check_box
                              : Icons.check_box_outline_blank,
                          size: 25,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      );
                    },
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
