typedef FileTimes = ({DateTime? created, DateTime? modified, DateTime? accessed});

Future<FileTimes?> statFile(String path) async => null;

Future<int?> fileLength(String path) async => null;
Future<bool> canWrite(String path) async => false;
Future<bool> writeFile(String path, List<int> bytes) async => false;
Future<String?> tempFile(String name, List<int> bytes) async => null;
void dropTemp(String path) {}
