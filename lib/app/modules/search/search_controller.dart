import 'package:get/get.dart';

/// 搜索页面控制器：管理搜索关键词与搜索结果状态。
class SearchController extends GetxController {
  /// 当前搜索关键词
  final RxString query = ''.obs;

  /// 是否正在搜索中
  final RxBool searching = false.obs;

  /// 更新搜索关键词（由导航栏搜索框输入触发）
  void setQuery(String value) => query.value = value;

  /// 提交搜索（TODO: 数据源就绪后实现过滤/请求逻辑）
  void submit(String value) {
    query.value = value;
    searching.value = true;
    // TODO: 接入真实搜索（按视频标题/标签过滤 Home / Theater 列表）
  }
}
