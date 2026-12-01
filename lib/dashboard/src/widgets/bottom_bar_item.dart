import 'package:badges/badges.dart' as badges;
import 'package:material_ui/material_ui.dart';

class BottomBarItem extends StatelessWidget {
  const BottomBarItem({
    super.key,
    this.icon,
    this.iconData,
    required this.text,
    required this.onTap,
    required this.isSelected,
    this.badgeCount = 0,
  });

  final String text;

  /// An asset icon, or else [iconData].
  final String? icon;
  final IconData? iconData;
  final VoidCallback onTap;
  final bool isSelected;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            badges.Badge(
              showBadge: badgeCount > 0,
              badgeContent: Text(
                badgeCount.toString(),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 5),
                child: icon != null
                    ? ImageIcon(
                        AssetImage(icon!),
                        color: bottomBarItemColor(context),
                        size: 20,
                      )
                    : Icon(
                        iconData,
                        color: bottomBarItemColor(context),
                        size: 20,
                      ),
              ),
            ),
            Text(
              text.toUpperCase(),
              softWrap: false,
              overflow: TextOverflow.fade,
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: bottomBarItemColor(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color bottomBarItemColor(BuildContext context) {
    final Color one = Theme.of(context).colorScheme.onSurface;
    final Color two = Theme.of(context).colorScheme.onSurface;
    late Color selectedColor;
    if (Theme.of(context).brightness == Brightness.light) {
      selectedColor = one;
    } else {
      selectedColor = two;
    }
    return isSelected ? selectedColor : Theme.of(context).colorScheme.outline;
  }
}
