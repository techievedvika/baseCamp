import 'package:get/get.dart';
import '../local_db/database_helper.dart';

class SyncController extends GetxController {
  var pendingCount = 0.obs;

  // 🔄 Load count
  Future<void> loadPendingCount() async {
    final count = await LocalDB.instance.getPendingCount();
    pendingCount.value = count;
  }
}