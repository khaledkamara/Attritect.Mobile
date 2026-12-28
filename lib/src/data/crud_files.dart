import 'dart:typed_data';

class CrudFile {
  const CrudFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// Lets people choose and save files. `DeviceFiles` (package `attritect_mobile_device`) uses the phone's own screens.
abstract interface class CrudFiles {
  /// The chosen Excel or CSV file, or null when they changed their mind.
  Future<CrudFile?> pick();

  /// False when they changed their mind.
  Future<bool> save(CrudFile file);
}
