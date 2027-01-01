import 'package:flutter/material.dart';

/// Opens the Kitsu character [id].
///
/// Entry point of the people unit: until it lands, an empty page opens.
Future<void> openKitsuCharacter(BuildContext context, String id) => _pending(context);

/// Opens the Kitsu person (voice actor, staff) [id].
///
/// Entry point of the people unit: until it lands, an empty page opens.
Future<void> openKitsuPerson(BuildContext context, String id) => _pending(context);

/// Opens the Kitsu company (studio, producer, licensor) [id].
///
/// Entry point of the people unit: until it lands, an empty page opens.
Future<void> openKitsuCompany(BuildContext context, String id) => _pending(context);

Future<void> _pending(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(appBar: AppBar()),
    ));
