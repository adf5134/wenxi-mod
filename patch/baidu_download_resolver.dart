import '../../core/json.dart';
import '../../diagnostics/app_log.dart';
import '../http.dart';
import 'baidu_resolved_link.dart';
import 'baidu_local_preview.dart';
import 'baidu_fast_link.dart';

/// Account downloads always resolve on the device, regardless of file size.
class BaiduDownloadResolver {
  BaiduDownloadResolver(JsonHttp http, {BaiduLinkLookup? local})
    : _fast = BaiduFastLink(http),
      _local = local ?? BaiduLocalPreview(http).resolve;

  final BaiduFastLink _fast;
  final BaiduLinkLookup _local;

  Future<BaiduResolvedLink> resolve({
    required String cookie,
    required String path,
    required String fileId,
    required String appId,
    required Json device,
    int fileSize = 0,
  }) async {
    RequestScope.checkpoint();
    // 先试客户端高速链（appall 系，sl=0）；失败回退到本地预览/官方限速链。
    try {
      final result = await _fast.resolve(
        cookie: cookie,
        path: path,
        fileId: fileId,
        appId: appId,
        device: device,
      );
      RequestScope.checkpoint();
      DiagnosticLog.event(
        'baidu.download_route',
        fields: {
          'route': 'fast-locatedownload',
          'profile': result.profile,
          'fileSize': fileSize,
        },
      );
      return result;
    } catch (_) {
      RequestScope.checkpoint();
      DiagnosticLog.event(
        'baidu.download_route_fallback',
        fields: {'route': 'local-preview'},
      );
    }
    try {
      final result = await _local(
        cookie: cookie,
        path: path,
        fileId: fileId,
        appId: appId,
        device: device,
      );
      RequestScope.checkpoint();
      DiagnosticLog.event(
        'baidu.download_route',
        fields: {
          'route': 'local',
          'profile': result.profile,
          'fileSize': fileSize,
        },
      );
      return result;
    } catch (_) {
      RequestScope.checkpoint();
      rethrow;
    }
  }
}
