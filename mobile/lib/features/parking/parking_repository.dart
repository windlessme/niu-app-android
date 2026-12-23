import '../../core/demo/demo_data.dart';
import '../../core/session/campus_session.dart';
import 'parking_client.dart';
import 'parking_data.dart';

/// Signs in to the parking system through the school login and reads the
/// student's spaces; sample data in the review demo.
Future<ParkingOverview> loadParking(CampusSession session) async {
  if (session.isDemo) return ParkingOverview(DemoData.parking);
  final epoch = session.coordinator.epoch;
  final client = ParkingClient();
  try {
    await client.signIn(await session.grantedGuid(parkingAddress));
    session.coordinator.requireCurrent(epoch);
    final result = await client.overview();
    session.coordinator.requireCurrent(epoch);
    return result;
  } finally {
    client.close();
  }
}
