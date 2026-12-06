import 'dart:convert';
import '../../core/json.dart';
import '../../domain/auth.dart';
import '../http.dart';
import 'baidu_resolved_link.dart';

/// 百度网盘高速取链：客户端版 locatedownload，使用固定的客户端签名参数。
/// 与 MoePal / Cloudn 同源算法，返回 appall 系高速直链（sl=0，不限速）。
/// 失败时由调用方回退到原有的 BaiduLocalPreview（限速链）。
class BaiduFastLink {
  BaiduFastLink(this.http);
  final JsonHttp http;

  // 固定客户端身份参数（来自百度网盘 Android 客户端 / Cloudn Baidu.swift）。
  static const _rand = '5ed606e9da222cde0474cdf70eda884b';
  static const _devuid = '0F1E9FC2E084472DA5A61C4CF4C759AF';
  static const _deviceid = '348642637967375013';
  static const _psign = '860a071f77c860e8cea06e4e54c518f3';
  static const _version = '2.2.111.34';
  static const _versionApp = '12.24.6';
  static const _ua =
      'netdisk;12.24.6;piano;android-android;16;JSbridge4.4.0;jointBridge;1.1.0;';

  Future<BaiduResolvedLink> resolve({
    required String cookie,
    required String path,
    required String fileId,
    required String appId,
    required Json device,
  }) async {
    RequestScope.checkpoint();
    final uri = Uri.parse('https://d.pcs.baidu.com/rest/2.0/pcs/file');
    final query = <String, Object?>{
      'method': 'locatedownload',
      'app_id': appId,
      'clienttype': 17,
      'ver': '4.0',
      'ant': 1,
      'check_blue': 1,
      'es': 1,
      'esl': 1,
      'apn_id': '1_-1',
      'freeisp': 0,
      'queryfree': 0,
      'use': 1,
      'dtype': 1,
      'eck': 1,
      'ehps': 1,
      'err_ver': '1.0',
      'network_type': 'WIFI',
      'channel': 0,
      'path': path,
      'time': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'rand': _rand,
      'devuid': _devuid,
      'cuid': _devuid,
      'deviceid': _deviceid,
      'psign': _psign,
      'version': _version,
      'version_app': _versionApp,
      'vip': 0,
    };
    final url = uri.replace(queryParameters: {
      for (final entry in query.entries) entry.key: '${entry.value}',
    }).toString();
    final response = await http.request(
      'POST',
      url,
      body: '0',
      headers: {
        'Cookie': cookie,
        'User-Agent': _ua,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      followRedirects: false,
    );
    RequestScope.checkpoint();
    if (response.status == 401) {
      throw const AccountLoginRequired('百度登录已失效，请重新网页登录');
    }
    if (!response.successful) {
      throw AppException('百度高速取链失败（HTTP ${response.status}）');
    }
    final data = response.json;
    // locatedownload 成功时不返回 errno/error_code，缺失即视为成功。
    final hasCode = data.containsKey('error_code') || data.containsKey('errno');
    final code = data.integer('error_code', data.integer('errno', 0));
    if (hasCode && code != 0) {
      throw AppException('百度高速取链失败（errno=$code）');
    }
    final link = _pickUrl(data.list('urls'));
    if (link.isEmpty) {
      throw const AppException('百度未返回可用高速直链');
    }
    return BaiduResolvedLink(url: link);
  }

  /// 优先 encrypt=0 的 https 明文链，跳过 d2-ant 加密通道。
  static String _pickUrl(List<Json> candidates) {
    final valid = candidates.where((e) => e.str('url').isNotEmpty).toList();
    final plain = valid.where((e) => !e.containsKey('encrypt') || e.integer('encrypt') == 0).toList();
    final https = <String>[
      for (final e in plain)
        if (e.str('url').startsWith('https')) e.str('url'),
    ];
    if (https.isNotEmpty) return https.first;
    if (plain.isNotEmpty) return plain.first.str('url');
    for (final e in valid) {
      if (e.str('url').startsWith('https')) return e.str('url');
    }
    return valid.isEmpty ? '' : valid.first.str('url');
  }
}
