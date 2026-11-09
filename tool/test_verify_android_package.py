"""Regression for APKs that Gradle accepted without a Dart executable."""
import hashlib
from pathlib import Path
import tempfile
import unittest
import zipfile

from verify_android_package import verify


class PackageVerificationTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.apk = Path(self.temp.name) / 'test.apk'
        self.payloads = {
            'AndroidManifest.xml': b'manifest',
            'assets/flutter_assets/AssetManifest.bin': b'assets',
            'assets/flutter_assets/NativeAssetsManifest.json': b'{}',
            'lib/x86_64/libflutter.so': b'engine',
            'assets/flutter_assets/kernel_blob.bin': b'kernel',
            'assets/flutter_assets/vm_snapshot_data': b'vm',
            'assets/flutter_assets/isolate_snapshot_data': b'isolate',
        }

    def write(self):
        with zipfile.ZipFile(self.apk, 'w') as archive:
            for name, content in self.payloads.items():
                archive.writestr(name, content)

    def test_debug_payloads_and_digest(self):
        self.write()
        result = verify(self.apk, 'debug', ['x86_64'])
        self.assertEqual(result['sha256'], hashlib.sha256(self.apk.read_bytes()).hexdigest())
        self.assertEqual(result['bytes'], self.apk.stat().st_size)

    def test_missing_kernel_is_rejected(self):
        del self.payloads['assets/flutter_assets/kernel_blob.bin']
        self.write()
        with self.assertRaisesRegex(ValueError, 'kernel_blob.bin'):
            verify(self.apk, 'debug', ['x86_64'])

    def test_empty_snapshot_is_rejected(self):
        self.payloads['assets/flutter_assets/isolate_snapshot_data'] = b''
        self.write()
        with self.assertRaisesRegex(ValueError, 'isolate_snapshot_data'):
            verify(self.apk, 'debug', ['x86_64'])

    def test_empty_vm_snapshot_is_valid_but_absent_is_not(self):
        key = 'assets/flutter_assets/vm_snapshot_data'
        self.payloads[key] = b''
        self.write()
        verify(self.apk, 'debug', ['x86_64'])
        del self.payloads[key]
        self.write()
        with self.assertRaisesRegex(ValueError, 'vm_snapshot_data'):
            verify(self.apk, 'debug', ['x86_64'])

    def test_wrong_architecture_is_rejected(self):
        self.write()
        with self.assertRaisesRegex(ValueError, 'lib/arm64-v8a/libflutter.so'):
            verify(self.apk, 'debug', ['arm64-v8a'])

    def test_third_party_library_cannot_advertise_an_unbuilt_abi(self):
        self.payloads['lib/arm64-v8a/libonnxruntime.so'] = b'ocr'
        self.write()
        with self.assertRaisesRegex(ValueError, 'Unexpected native ABIs.*arm64-v8a'):
            verify(self.apk, 'debug', ['x86_64'])

    def test_release_requires_aot_for_every_requested_abi(self):
        self.payloads = {key: value for key, value in self.payloads.items()
                         if not key.endswith(('.bin', '_data'))}
        self.payloads['assets/flutter_assets/AssetManifest.bin'] = b'assets'
        self.payloads['lib/x86_64/libapp.so'] = b'aot'
        self.payloads['lib/arm64-v8a/libflutter.so'] = b'engine'
        self.write()
        with self.assertRaisesRegex(ValueError, 'lib/arm64-v8a/libapp.so'):
            verify(self.apk, 'release', ['x86_64', 'arm64-v8a'])
        self.payloads['lib/arm64-v8a/libapp.so'] = b'aot-arm'
        self.write()
        verify(self.apk, 'release', ['x86_64', 'arm64-v8a'])

    def test_corrupt_zip_is_rejected(self):
        self.apk.write_bytes(b'not an apk')
        with self.assertRaises(zipfile.BadZipFile):
            verify(self.apk, 'debug', ['x86_64'])


if __name__ == '__main__':
    unittest.main()
