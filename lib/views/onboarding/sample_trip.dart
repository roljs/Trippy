import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/repositories/mock_trip_repository.dart';
import '../../models/models.dart';
import '../ui/ui.dart';

const sampleUserId = 'sample_user';
const sampleTripId = 'sample_lisbon';
const sampleGroupCode = 'FRIENDS';
const _friend = 'sample_friend';

/// Documents of the sample trip. They exist only in the storage of the device.
const sampleBooking = 'https://sample.trippy.invalid/booking.png';
const sampleBoardingPass = 'https://sample.trippy.invalid/boarding_pass.png';

/// Without the example trips that the repository starts with
class _EmptyRepository extends MockTripRepository {
  @override
  Stream<List<Trip>> watchTripsForUser(String userId) =>
      super.watchTripsForUser(userId).map((trips) =>
          [for (final trip in trips) if (trip.getRole(userId) != null) trip]);
}

/// Invented trips that are never saved anywhere. Today is their second day.
Future<MockTripRepository> sampleTrips(DateTime now) async {
  final repo = _EmptyRepository();
  for (final trip in await repo.getTripsForUser('')) {
    await repo.deleteTrip(trip.id);
  }
  DateTime day(int offset, [int hour = 0, int minute = 0]) =>
      DateTime(now.year, now.month, now.day + offset, hour, minute);

  Trip trip(String id, String title, String place, int from, int to,
          {String owner = sampleUserId}) =>
      Trip(
        id: id,
        title: title,
        destination: place,
        startDate: day(from),
        endDate: day(to),
        ownerId: owner,
        inviteCode: 'SAMPLE-${id.length}',
        members: {owner: MemberRole.owner},
        createdAt: now,
        updatedAt: now,
      );

  Activity plan(String id, int on, String start, String end, String title,
          String place, ActivityCategory category, {String? meal}) =>
      Activity(
        id: 'sample_$id',
        tripId: sampleTripId,
        date: day(on),
        startTime: start,
        endTime: end,
        title: title,
        location: place,
        category: category,
        mealType: meal,
      );

  await repo.createTrip(
      trip(sampleTripId, 'Lisbon in spring', 'Lisbon, Portugal', -1, 3));
  await repo.createTrip(
      trip('sample_alps', 'Hiking in the Alps', 'Zermatt, Switzerland', 60, 65));
  await repo.addStay(Stay(
    id: 'sample_stay',
    tripId: sampleTripId,
    type: StayType.hotel,
    name: 'Alfama House',
    address: 'Rua dos Remédios 44, Lisbon',
    checkInDate: day(-1, 15),
    checkOutDate: day(3, 11),
    confirmationCode: 'ALF-48213',
    attachments: const ['Booking|$sampleBooking'],
  ));
  for (final activity in [
    plan('castle', 0, '10:00', '12:00', 'São Jorge Castle',
        'Castelo de São Jorge, Lisbon', ActivityCategory.attraction),
    plan('lunch', 0, '12:30', '13:30', 'Lunch at Time Out Market',
        'Time Out Market, Lisbon', ActivityCategory.dining,
        meal: 'Lunch'),
    plan('tram', 0, '15:00', '16:00', 'Ride on tram 28',
        'Martim Moniz, Lisbon', ActivityCategory.attraction),
    plan('sintra', 1, '09:30', '13:00', 'Pena Palace', 'Pena Palace, Sintra',
        ActivityCategory.attraction),
    plan('belem', 2, '10:00', '12:00', 'Belém Tower', 'Belém Tower, Lisbon',
        ActivityCategory.attraction),
  ]) {
    await repo.addActivity(activity);
  }

  await repo.createTripGroup(
    group: TripGroup(
      id: 'sample_group',
      title: 'Friends in Lisbon',
      destination: 'Lisbon, Portugal',
      startDate: day(0),
      endDate: day(4),
      inviteCode: sampleGroupCode,
      createdByUserId: _friend,
      memberUserIds: const [_friend],
      partyTrips: const {},
      createdAt: now,
      updatedAt: now,
    ),
    initialPartyTrip: trip(
        'sample_friends', 'Lisbon with Maya', 'Lisbon, Portugal', 0, 4,
        owner: _friend),
    partyDisplayName: 'Maya & Alex',
  );
  return repo;
}

/// Draws the documents, so that no pictures have to come with the app.
Future<Map<String, Uint8List>> sampleDocuments() async => {
      sampleBooking: await _draw(
          'Alfama House', 'Booking ALF-48213', 'Guest: You\nRoom with a view'),
      sampleBoardingPass: await _draw(
          'Boarding pass', 'TAP 211 to Newark', 'Seat 14A\nSample, not valid'),
    };

Future<Uint8List> _draw(String title, String code, String text) async {
  const width = 720.0, height = 960.0;
  const c = TideColors.light;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, width, height),
        Paint()..color = c.surface)
    ..drawRect(
        const Rect.fromLTWH(0, 0, width, 150), Paint()..color = c.header);
  void write(String text, double top, double size, Color color,
      [FontWeight weight = FontWeight.w500]) {
    TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
          text: text,
          style: TextStyle(
              fontFamily: 'Figtree',
              fontSize: size,
              height: 1.4,
              fontWeight: weight,
              color: color)),
    )
      ..layout(maxWidth: width - 112)
      ..paint(canvas, Offset(56, top));
  }

  write(title, 44, 44, c.onHeader, FontWeight.w700);
  write(code, 200, 38, c.ink, FontWeight.w700);
  write(text, 262, 30, c.inkMuted);
  // Looks like a code but leads nowhere
  const cells = 21, cell = 20.0;
  final ink = Paint()..color = c.ink;
  for (var row = 0; row < cells; row++) {
    for (var column = 0; column < cells; column++) {
      bool ring(int r, int k) {
        final y = row - r, x = column - k;
        if (y < 0 || y > 6 || x < 0 || x > 6) return false;
        return y == 0 || y == 6 || x == 0 || x == 6 ||
            (y > 1 && y < 5 && x > 1 && x < 5);
      }

      final corner = (row < 8 && (column < 8 || column > 12)) ||
          (row > 12 && column < 8);
      final dark = corner
          ? ring(0, 0) || ring(0, 14) || ring(14, 0)
          : (row * 7 + column * 11 + row * column + title.length) % 5 < 2;
      if (dark) {
        canvas.drawRect(
            Rect.fromLTWH((width - cells * cell) / 2 + column * cell,
                430 + row * cell, cell + .5, cell + .5),
            ink);
      }
    }
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width.toInt(), height.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}
