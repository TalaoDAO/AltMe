import 'package:material_ui/material_ui.dart';

void sensibleRoute({
  required BuildContext context,
  required Route<dynamic> route,
  required bool isSameRoute,
}) {
  if (isSameRoute) {
    Navigator.of(context).pushReplacement<void, void>(route);
  } else {
    Navigator.of(context).push<void>(route);
  }
}
