import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Profile photos on Cloudinary, uploaded with an unsigned upload preset
/// (no API secret in the app).
class CloudinaryService {
  static Future<String> uploadProfilePhoto(String filePath, String uid) async {
    if (AppConfig.cloudinaryCloudName == 'YOUR_CLOUD_NAME') {
      throw Exception('Cloudinary is not configured. Set CLOUDINARY_CLOUD_NAME in lib/config.dart.');
    }
    final uri = Uri.parse('https://api.cloudinary.com/v1_1/${AppConfig.cloudinaryCloudName}/image/upload');
    final req = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = AppConfig.cloudinaryUploadPreset
      ..fields['folder'] = 'checktick/profiles'
      // Unsigned presets cannot overwrite, so each upload gets its own id.
      ..fields['public_id'] = '${uid}_${DateTime.now().millisecondsSinceEpoch}'
      ..files.add(await http.MultipartFile.fromPath('file', filePath));
    final res = await http.Response.fromStream(await req.send());
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception((data['error'] as Map?)?['message'] ?? 'Upload failed (${res.statusCode})');
    }
    final url = data['secure_url'] as String;
    // Ask Cloudinary for a small square, face-centred version.
    return url.replaceFirst('/upload/', '/upload/c_fill,g_face,w_400,h_400,q_auto,f_auto/');
  }
}
