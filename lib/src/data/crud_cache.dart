/// Keeps the menu and page descriptions of a server between runs; never rows. `DeviceCache` (package
/// `attritect_mobile_device`) keeps them in files.
abstract interface class CrudCache {
  Future<String?> read(String key);

  /// Saves the text, or removes it when null.
  Future<void> write(String key, String? text);
  Future<void> clear();
}
