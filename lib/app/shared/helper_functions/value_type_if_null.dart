import 'package:altme/app/shared/helper_functions/image_data.dart';

/// The MIME type of [data] when it is a picture given as a `data:` URI, else
/// `null`. Every JPEG 2000 type (`image/jp2`, `image/jpx`, `image/j2k`,
/// `image/jpeg2000`) comes back as [jpeg2000MimeType].
String? valueTypeIfNull(dynamic data) {
  if (data is String) {
    if (data.startsWith('data:image/jpeg;base64')) {
      return 'image/jpeg';
    }
    if (data.startsWith('data:image/png;base64')) {
      return 'image/png';
    }
    if (_jpeg2000DataUri.hasMatch(data)) {
      return jpeg2000MimeType;
    }
  }
  return null;
}

final _jpeg2000DataUri = RegExp('^data:image/(jp2|jpx|j2k|jpeg2000);base64');
