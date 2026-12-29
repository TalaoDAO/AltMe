import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/widgets/credential_summary_card.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/mdoc_proximity/helpers/mdoc_credential_model.dart';
import 'package:altme/oidc4vc/helper_function/flatten_claims_for_display.dart';
import 'package:altme/oidc4vc/widget/claim_list.dart';
import 'package:altme/oidc4vc/widget/claim_rows.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mdoc_proximity/mdoc_proximity.dart';

/// What a reader asks for: as on the OIDC4VP share screen, the summary card
/// of each attestation that can answer a requested document with its
/// requested data elements and their values. Who asks is not shown.
///
/// Each requested document is answered by one of the wallet's [candidates]
/// for its type; the user picks with the check box at the end of the cards,
/// or a tap on a card, when there are several. Every requested element the
/// chosen attestation holds is shared; one it does not hold reads "—". A
/// document with no candidate cannot be shared.
class MdocRequestView extends StatefulWidget {
  /// Creates the view.
  const MdocRequestView({
    super.key,
    required this.documents,
    required this.candidates,
    required this.onShare,
    required this.onDecline,
  });

  /// The reader's request.
  final List<ProximityDocumentRequest> documents;

  /// docType → the credentials that can answer it.
  final Map<String, List<CredentialModel>> candidates;

  /// Called with one disclosure per document the user shares.
  final void Function(List<ProximityDisclosure> disclosures) onShare;

  /// Called when the user declines.
  final VoidCallback onDecline;

  @override
  State<MdocRequestView> createState() => _MdocRequestViewState();
}

class _MdocRequestViewState extends State<MdocRequestView> {
  /// docType → the candidate chosen to answer it; the first by default.
  late final Map<String, CredentialModel> _chosen = {
    for (final document in widget.documents)
      if (_candidatesOf(document.docType).firstOrNull
          case final CredentialModel credential)
        document.docType: credential,
  };

  List<CredentialModel> _candidatesOf(String docType) =>
      widget.candidates[docType] ?? const [];

  /// One disclosure per document an attestation answers: every requested
  /// element the chosen attestation holds.
  List<ProximityDisclosure> _disclosures() => [
    for (final document in widget.documents)
      if (_chosen[document.docType] case final CredentialModel credential)
        if (_heldElements(document, credential) case final elements
            when elements.isNotEmpty)
          ProximityDisclosure(
            mdoc: credential.proximityMdoc,
            elements: elements,
          ),
  ];

  /// name space → the elements of [document] that [credential] holds.
  static Map<String, List<String>> _heldElements(
    ProximityDocumentRequest document,
    CredentialModel credential,
  ) => {
    for (final ns in document.nameSpaces.entries)
      if ([
            for (final element in ns.value.keys)
              if (credential.mdocValue(ns.key, element) != null) element,
          ]
          case final elements when elements.isNotEmpty)
        ns.key: elements,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final disclosures = _disclosures();

    return ColoredBox(
      color: colorScheme.reviewBackground,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                children: [
                  for (final (index, document) in widget.documents.indexed)
                    if (_candidatesOf(document.docType).isEmpty) ...[
                      if (index > 0) const SizedBox(height: 16),
                      _UnavailableDocument(docType: document.docType),
                    ] else
                      for (final (position, candidate) in _candidatesOf(
                        document.docType,
                      ).indexed) ...[
                        if (index > 0 || position > 0)
                          const SizedBox(height: 16),
                        _CandidateCard(
                          document: document,
                          credential: candidate,
                          // The user picks among the candidates of a
                          // document when it has several.
                          selected: _candidatesOf(document.docType).length < 2
                              ? null
                              : _chosen[document.docType]?.id == candidate.id,
                          onSelected: () => setState(
                            () => _chosen[document.docType] = candidate,
                          ),
                        ),
                      ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(l10n.onlyInformationShownWillBeShared),
            const SizedBox(height: 8),
            MyElevatedButton(
              text: l10n.shareInformationButtonLabel,
              onPressed: disclosures.isEmpty
                  ? null
                  : () => widget.onShare(disclosures),
            ),
            const SizedBox(height: 8),
            MyOutlinedButton(
              text: l10n.dontShareLabel,
              onPressed: widget.onDecline,
            ),
          ],
        ),
      ),
    );
  }
}

/// An attestation that can answer a requested document, as on the OIDC4VP
/// share screen: its summary card, then a row per requested element with its
/// value. With several candidates, a check box at the end of the card, and a
/// tap on the card picks it.
class _CandidateCard extends StatelessWidget {
  const _CandidateCard({
    required this.document,
    required this.credential,
    required this.selected,
    required this.onSelected,
  });

  final ProximityDocumentRequest document;
  final CredentialModel credential;

  /// Whether the user picked this candidate, when its document has several.
  /// `null` when there is nothing to pick.
  final bool? selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final languageCode = Localizations.localeOf(context).languageCode;
    final selected = this.selected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 20,
      children: [
        CredentialSummaryCard(
          credentialModel: credential,
          onTap: selected == null ? null : onSelected,
          trailing: selected == null
              ? null
              : CredentialSelectionMark(selected: selected),
        ),
        ClaimRows(
          title: l10n.sharedDataTitle,
          claims: [
            for (final ns in document.nameSpaces.entries)
              for (final element in ns.value.entries)
                ..._rows(
                  label: credential.mdocLabel(
                    ns.key,
                    element.key,
                    languageCode,
                  ),
                  value: credential.mdocValue(ns.key, element.key),
                  note: element.value ? l10n.mdocProximityWillRetain : null,
                ),
          ],
        ),
      ],
    );
  }

  /// The rows of one element: an object or a list is not shown as JSON, its
  /// members follow its row, one level in. [note] is said under the
  /// element's own row.
  static List<ClaimEntry> _rows({
    required String label,
    required Object? value,
    String? note,
  }) {
    final rows = claimRows(label: label, value: value ?? '—');
    return [
      ClaimEntry(label: rows.first.label, value: rows.first.value, note: note),
      ...rows.skip(1),
    ];
  }
}

/// A requested document the wallet holds no attestation for.
class _UnavailableDocument extends StatelessWidget {
  const _UnavailableDocument({required this.docType});

  final String docType;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return EntityCard(
      name: docType,
      label: context.l10n.mdocProximityDocumentUnavailable,
      leading: Icon(Icons.block, color: colorScheme.error),
    );
  }
}
