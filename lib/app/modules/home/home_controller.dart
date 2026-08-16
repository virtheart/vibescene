import 'package:get/get.dart';

/// Home 页面控制器
class HomeController extends GetxController {
  /// 当前播放视频索引（由 AppVideoPlayer 回调更新，驱动信息栏/操作栏联动）
  final RxInt videoIndex = 0.obs;
}
