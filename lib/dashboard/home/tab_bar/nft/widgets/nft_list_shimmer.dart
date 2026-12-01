import 'package:altme/app/app.dart';
import 'package:altme/dashboard/home/tab_bar/nft/widgets/nft_item_shimmer.dart';
import 'package:material_ui/material_ui.dart';

class NftListShimmer extends StatelessWidget {
  const NftListShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: GridView.builder(
            physics: const BouncingScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: Sizes.nftItemRatio,
            ),
            itemBuilder: (_, __) => const NftItemShimmer(),
            itemCount: 12,
          ),
        ),
      ],
    );
  }
}
