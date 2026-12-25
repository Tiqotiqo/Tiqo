import 'package:flutter/foundation.dart';

const _mit = '''Copyright (c) Microsoft Corporation

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.''';

bool _done = false;

void addVoiceLicences() {
  if (_done) return;
  _done = true;
  LicenseRegistry.addLicense(() => Stream.fromIterable(const [
        LicenseEntryWithLineBreaks(['ONNX Runtime'], _mit),
        LicenseEntryWithLineBreaks(['eSpeak NG'], 'eSpeak NG is free software, released under the GNU General Public License version 3 or later.\n\nhttps://github.com/espeak-ng/espeak-ng'),
        LicenseEntryWithLineBreaks(['Piper voices'], 'Sharvard: Sharvard Corpus, University of Edinburgh, CC BY 3.0.\nKristin, Norman: LibriVox recordings, public domain.\n\nhttps://huggingface.co/rhasspy/piper-voices'),
      ]));
}
