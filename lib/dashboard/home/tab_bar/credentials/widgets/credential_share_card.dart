import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/selective_disclosure/selective_disclosure.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The card of [credentialModel] as every screen that shows what a credential
/// holds displays it: the issuer's picture of the card when there is one,
/// else the credential's own display, with its portrait.
class CredentialCardImage extends StatelessWidget {
  const CredentialCardImage({
    super.key,
    required this.credentialModel,
    this.portraitTappable = false,
  });

  final CredentialModel credentialModel;

  /// Whether a tap on the portrait shows it full screen.
  final bool portraitTappable;

  @override
  Widget build(BuildContext context) {
    final picture = SelectiveDisclosure(credentialModel).getPicture;
    if (picture != null) return PictureDisplay(credentialImage: picture);
    return CredentialDisplay(
      credentialModel: credentialModel,
      credDisplayType: CredDisplayType.List,
      profileSetting: context.read<ProfileCubit>().state.model.profileSetting,
      isDiscover: false,
      showPortrait: true,
      portraitTappable: portraitTappable,
    );
  }
}

/// A credential being shared or read: its card, then its fields as
/// `CredentialField`s with `showVertically`, in the colors of the surface.
class CredentialShareCard extends StatelessWidget {
  const CredentialShareCard({
    super.key,
    required this.credentialModel,
    required this.children,
    this.belowImage,
    this.onTap,
    this.portraitTappable = false,
  });

  final CredentialModel credentialModel;

  /// Shown right under the card's picture, e.g. a selection mark.
  final Widget? belowImage;

  /// Called when the card is tapped anywhere a field does not handle the
  /// tap itself.
  final VoidCallback? onTap;

  /// Whether a tap on the card's portrait shows it full screen.
  final bool portraitTappable;

  /// The fields shown under the card.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: _wrapInTap(
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              CredentialCardImage(
                credentialModel: credentialModel,
                portraitTappable: portraitTappable,
              ),
              if (belowImage != null) belowImage!,
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _wrapInTap(Widget child) =>
      onTap == null ? child : TransparentInkWell(onTap: onTap, child: child);
}
