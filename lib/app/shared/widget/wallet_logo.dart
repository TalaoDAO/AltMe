import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/flavor/flavor.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class WalletLogo extends StatelessWidget {
  const WalletLogo({
    super.key,
    this.height,
    this.width,
    this.showPoweredBy = false,
  });

  final double? height;
  final double? width;
  final bool showPoweredBy;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final FlavorCubit flavorCubit = context.read<FlavorCubit>();
        final profileModel = state.model;
        final walletLogo = flavorCubit.state == FlavorMode.development
            ? ImageStrings.appLogoDev
            : flavorCubit.state == FlavorMode.staging
            ? ImageStrings.appLogoStage
            : ImageStrings.appLogo;

        // The logo of the received configuration, when it gives one.
        String? configurationLogo;
        if (profileModel.profileType == ProfileType.enterprise) {
          final isLightTheme = Theme.of(context).brightness == Brightness.light;
          final generalOptions = profileModel.profileSetting.generalOptions;
          configurationLogo =
              [
                if (isLightTheme) generalOptions.companyLogoLight,
                generalOptions.companyLogo,
              ].firstWhere(
                (logo) => logo != null && logo.isNotEmpty,
                orElse: () => null,
              );
        }
        final image = configurationLogo ?? walletLogo;

        return Column(
          children: [
            Center(
              child: SizedBox(
                width: width,
                height: height,
                child:
                    (Uri.parse(image).isAbsolute || configurationLogo != null)
                    ? CachedImageFromNetwork(
                        image,
                        fit: BoxFit.contain,
                        width: width,
                        bgColor: Colors.transparent,
                        height: height,
                        errorMessage: '',
                        showLoading: false,
                      )
                    : Image.asset(
                        image,
                        fit: BoxFit.contain,
                        width: width,
                        height: height,
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
