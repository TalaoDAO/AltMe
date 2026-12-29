import 'dart:convert';
import 'dart:typed_data';

import 'package:altme/app/app.dart';
import 'package:altme/chat_room/chat_room.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/widgets/credential_summary_card.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:altme/mdoc_proximity/cubit/mdoc_reader_cubit.dart';
import 'package:altme/mdoc_proximity/cubit/reader_issuer_cubit.dart';
import 'package:altme/mdoc_proximity/helpers/mdoc_credential_model.dart';
import 'package:altme/mdoc_proximity/helpers/reader_credential_model.dart';
import 'package:altme/mdoc_proximity/helpers/reader_issuer.dart';
import 'package:altme/mdoc_proximity/helpers/reader_trusted_roots.dart';
import 'package:altme/mdoc_proximity/widgets/proximity_message.dart';
import 'package:altme/oidc4vc/helper_function/flatten_claims_for_display.dart';
import 'package:altme/oidc4vc/widget/claim_list.dart';
import 'package:altme/oidc4vc/widget/claim_rows.dart';
import 'package:altme/selective_disclosure/selective_disclosure.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mdoc_proximity/mdoc_proximity.dart';
import 'package:oidc4vc/oidc4vc.dart';
import 'package:permission_handler/permission_handler.dart';

/// Reads mdocs from a holder's QR code, in person (ISO/IEC 18013-5).
class MdocReaderPage extends StatelessWidget {
  /// Creates the page.
  const MdocReaderPage({super.key, required this.qrUri, this.request});

  /// The holder's `mdoc:` device engagement.
  final String qrUri;

  /// What is asked for, and how the documents received are displayed; an
  /// mDL when `null`.
  final ReaderRequest? request;

  /// The route to this page.
  static Route<dynamic> route({
    required String qrUri,
    ReaderRequest? request,
  }) => MaterialPageRoute<void>(
    builder: (_) => MdocReaderPage(qrUri: qrUri, request: request),
    settings: const RouteSettings(name: '/MdocReaderPage'),
  );

  @override
  Widget build(BuildContext context) {
    final scanCubit = context.read<QRCodeScanCubit>();
    final query = request?.query ?? mdlReaderQuery;
    return BlocProvider(
      create: (_) => MdocReaderCubit(
        reader: MdocReader(),
        qrUri: qrUri,
        query: query,
        trustedRoots: readerTrustedRoots(
          context.read<ProfileCubit>().state.model.trustedList,
          query.keys,
        ),
      )..start(),
      child: MdocReaderView(
        credentialMetadata: request?.credentialMetadata,
        fetchIssuerMetadata: (url) => scanCubit.oidc4vc.getIssuerMetaData(
          baseUrl: url,
          dio: scanCubit.client.dio,
        ),
      ),
    );
  }
}

/// The reader session, one screen per state.
class MdocReaderView extends StatelessWidget {
  /// Creates the view.
  const MdocReaderView({
    super.key,
    required this.fetchIssuerMetadata,
    this.credentialMetadata,
  });

  /// How the issuers' metadata is fetched, for their name and logo.
  final IssuerMetadataFetcher fetchIssuerMetadata;

  /// The reader request's display of each document type (see
  /// [ReaderRequest.credentialMetadata]).
  final Map<String, dynamic>? credentialMetadata;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final background = Theme.of(context).colorScheme.reviewBackground;
    return BasePage(
      title: l10n.mdocReaderTitle,
      titleAlignment: Alignment.topCenter,
      titleLeading: const BackLeadingButton(),
      backgroundColor: background,
      appBarBackgroundColor: background,
      padding: const EdgeInsets.all(16),
      scrollView: false,
      body: BlocBuilder<MdocReaderCubit, ReaderState>(
        builder: (context, state) {
          final cubit = context.read<MdocReaderCubit>();
          return switch (state) {
            ReaderConnecting() => ProximityWaiting(l10n.mdocReaderConnecting),
            ReaderWaitingForResponse() => ProximityWaiting(
              l10n.mdocReaderWaitingForResponse,
            ),
            ReaderBluetoothRequired() => ProximityMessage(
              icon: Icons.bluetooth_disabled,
              text: l10n.mdocReaderBluetoothPermission,
              actions: [
                MyOutlinedButton(
                  text: l10n.mdocProximityOpenSettings,
                  onPressed: openAppSettings,
                ),
                MyElevatedButton(text: l10n.tryAgain, onPressed: cubit.start),
              ],
            ),
            ReaderSuccess(:final result) => MdocReaderResultView(
              result: result,
              fetchIssuerMetadata: fetchIssuerMetadata,
              credentialMetadata: credentialMetadata,
            ),
            ReaderFailure(:final message) => ProximityMessage(
              icon: Icons.error_outline,
              text: l10n.mdocReaderError,
              detail: message,
              actions: [
                MyElevatedButton(text: l10n.tryAgain, onPressed: cubit.start),
                MyOutlinedButton(
                  text: l10n.close,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          };
        },
      ),
    );
  }
}

/// What the holder shared that passed every check, and what did not pass.
class MdocReaderResultView extends StatelessWidget {
  /// Creates the view.
  const MdocReaderResultView({
    super.key,
    required this.result,
    required this.fetchIssuerMetadata,
    this.credentialMetadata,
  });

  /// The verified response.
  final ReaderResult result;

  /// How the issuers' metadata is fetched, for their name and logo.
  final IssuerMetadataFetcher fetchIssuerMetadata;

  /// The reader request's display of each document type, which wins over
  /// the issuer's (see [ReaderRequest.credentialMetadata]).
  final Map<String, dynamic>? credentialMetadata;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final languageCode = Localizations.localeOf(context).languageCode;
    return ListView(
      children: [
        if (result.documents.isEmpty && !result.hasErrors)
          Text(l10n.mdocReaderNothingShared),
        for (final document in result.documents)
          BlocProvider(
            create: (context) => ReaderIssuerCubit(
              document: document,
              trustedList: context.read<ProfileCubit>().state.model.trustedList,
              fetchIssuerMetadata: fetchIssuerMetadata,
              languageCode: languageCode,
            )..resolveDisplay(),
            child: _DocumentSection(
              document: document,
              metadata: switch (credentialMetadata?[document.docType]) {
                final Map<String, dynamic> metadata => metadata,
                _ => null,
              },
            ),
          ),
        if (result.hasErrors) ...[
          Row(
            children: [
              Icon(Icons.gpp_bad_outlined, color: colorScheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.mdocReaderNotVerified,
                  style: textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final docType in {
            ...result.failedDocTypes,
            ...result.documentErrors.keys,
          })
            _ErrorRow(
              title: docType,
              messages: result.documentErrors[docType] ?? const [],
            ),
          for (final docType in result.unrequestedDocTypes)
            _ErrorRow(title: docType, messages: [l10n.mdocReaderUnrequested]),
          if (result.responseErrors.isNotEmpty)
            _ErrorRow(
              title: l10n.mdocReaderResponseErrors,
              messages: result.responseErrors,
            ),
          const Divider(height: 32),
        ],
        MyElevatedButton(
          text: l10n.done,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.title, required this.messages});

  final String title;
  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: textTheme.bodyMedium),
          for (final message in messages)
            Text(message, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// A document the holder shared: who issued it, in a card with its logo and
/// trust mark, then the document's summary card and the data received, each
/// value at the end of its label's row.
class _DocumentSection extends StatelessWidget {
  const _DocumentSection({required this.document, this.metadata});

  final ReaderDocument document;
  final Map<String, dynamic>? metadata;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final note = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return BlocBuilder<ReaderIssuerCubit, ReaderIssuerState>(
      builder: (context, issuer) {
        final logoUri = issuer.logoUri;
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              // The document is read either way; only the mark differs, as
              // for an OIDC4VP issuer missing from the trusted list.
              EntityCard(
                label: l10n.issuedByLabel,
                name: issuer.name ?? _signerName(document) ?? l10n.unknown,
                leading: logoUri == null ? null : EntityLogo(logoUri: logoUri),
                trailing: TrustedMark(
                  isTrusted: issuer.isTrusted,
                  label: issuer.isTrusted
                      ? l10n.trustedIssuerLabel
                      : l10n.issuerNotVerifiedLabel,
                ),
              ),
              if (issuer.isTrusted)
                Text(l10n.mdocReaderDocumentVerified, style: note)
              else ...[
                Text(l10n.issuerNotVerifiedDescription, style: note),
                // The certificate checks that failed mean nothing to most
                // users: developers only.
                if (context.read<ProfileCubit>().state.model.isDeveloperMode)
                  for (final error in document.issuerTrustErrors)
                    Text(error, style: theme.textTheme.bodySmall),
              ],
              _DocumentCard(
                document: document,
                issuer: issuer,
                metadata: metadata,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The organisation, else the common name, of the certificate that signed
/// [document], for an issuer whose metadata gives no name.
String? _signerName(ReaderDocument document) {
  final signer = document.issuerCertificateChain.firstOrNull;
  if (signer == null) return null;
  final certificate = base64Encode(signer);
  return x509SubjectField(certificate, oid: x509OrganizationName) ??
      x509SubjectField(certificate, oid: x509CommonName);
}

/// A document the holder shared, shown as the OIDC4VP presentation screen
/// shows a credential: its summary card, then its elements as rows, with the
/// design and element names of the reader request's [metadata], else of the
/// issuer's metadata when it has them. A portrait is a row too: its picture
/// opens full screen on a tap.
class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.document,
    required this.issuer,
    this.metadata,
  });

  final ReaderDocument document;
  final ReaderIssuerState issuer;

  /// The `credential_metadata` the reader request gives the document type.
  final Map<String, dynamic>? metadata;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final languageCode = Localizations.localeOf(context).languageCode;
    final metadata = this.metadata;
    final credentialModel = readerCredentialModel(
      document,
      display:
          switch (metadata?['display']) {
            final List<dynamic> displays => extractDisplay(
              displays
                  .whereType<Map<String, dynamic>>()
                  .map(Display.fromJson)
                  .toList(),
              languageCode,
            ),
            _ => null,
          } ??
          issuer.credentialDisplay,
      credentialSupported: metadata ?? issuer.credentialSupported,
    );
    // The portrait the card would show stands in for the card, and is not
    // listed again among the data.
    final portrait = SelectiveDisclosure(credentialModel).portrait;
    final portraitBytes = _decodePortrait(portrait?.data);
    bool isPortrait(String nameSpace, String element) =>
        portraitBytes != null &&
        element == portrait!.key &&
        (portrait.parentKeyId == null || nameSpace == portrait.parentKeyId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 20,
      children: [
        if (portraitBytes != null)
          _Portrait(
            bytes: portraitBytes,
            label: _label(
              credentialModel,
              portrait!.parentKeyId ?? '',
              portrait.key,
              languageCode,
            ),
          )
        else
          CredentialSummaryCard(credentialModel: credentialModel),
        ClaimRows(
          title: l10n.mdocReaderSharedDataTitle,
          claims: [
            for (final nameSpace in document.nameSpaces.entries)
              for (final element in nameSpace.value.entries)
                if (!isPortrait(nameSpace.key, element.key))
                  ..._rows(
                    l10n,
                    label: _label(
                      credentialModel,
                      nameSpace.key,
                      element.key,
                      languageCode,
                    ),
                    value: readerDisplayValue(element.value),
                  ),
          ],
        ),
      ],
    );
  }
}

/// The portrait of a document read, in place of its card: framed and
/// raised, full screen on a tap.
class _Portrait extends StatelessWidget {
  const _Portrait({required this.bytes, required this.label});

  final Uint8List bytes;

  /// What screen readers say, e.g. "Portrait".
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final image = MemoryImage(bytes);
    return Center(
      child: Semantics(
        image: true,
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          elevation: 4,
          color: colorScheme.reviewCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: colorScheme.outlineVariant, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('credential_portrait'),
            onTap: () => Navigator.of(
              context,
            ).push<void>(PhotoViewer.route(imageProvider: image)),
            // The frame hugs the picture, 200 px high; until its first frame
            // is decoded, a passport photo's 3:4 box keeps the tap target.
            child: Image(
              image: image,
              height: 200,
              fit: BoxFit.contain,
              frameBuilder: (_, child, frame, wasSynchronouslyLoaded) =>
                  frame == null && !wasSynchronouslyLoaded
                  ? const SizedBox(width: 150, height: 200)
                  : child,
              errorBuilder: (_, _, _) =>
                  const SizedBox(width: 150, height: 200),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bytes of a portrait given as a `data:` URI or as base64.
Uint8List? _decodePortrait(String? portrait) =>
    portrait == null ? null : decodeImageData(portrait);

/// The issuer's display name of [element], else its identifier made readable.
String _label(
  CredentialModel credentialModel,
  String nameSpace,
  String element,
  String languageCode,
) {
  final label = credentialModel.mdocLabel(nameSpace, element, languageCode);
  return label == element ? readerElementLabel(element) : label;
}

/// The rows of a received element: an object or a list is not shown as
/// JSON, its members follow its row, one level in.
List<ClaimEntry> _rows(
  AppLocalizations l10n, {
  required String label,
  required Object? value,
}) => _isBytes(value)
    ? [ClaimEntry(label: label, value: _valueText(l10n, value))]
    : claimRows(
        label: label,
        value: value ?? '—',
        format: (value) => _valueText(l10n, value),
      );

/// A byte string that is not an image.
bool _isBytes(Object? value) =>
    value is List &&
    value.length >= 16 &&
    value.every((byte) => byte is int && byte >= 0 && byte <= 255);

/// How a received plain value reads; a `data:` image URI is shown as the
/// picture.
String _valueText(AppLocalizations l10n, Object? value) => switch (value) {
  true => l10n.yes,
  false => l10n.no,
  final List<dynamic> bytes when _isBytes(bytes) => '${bytes.length} bytes',
  _ => '$value',
};
