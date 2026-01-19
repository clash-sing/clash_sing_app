class BytesFormat {
  static String format(int bytes, {int decimals = 2}) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(decimals)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(decimals)} MB';
    } else {
      return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(decimals)} GB';
    }
  }
  static String formatSpeed(int bytes) {
    return '${format(bytes)}/s';
  }
  static String formatGB(int bytes) {
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

}