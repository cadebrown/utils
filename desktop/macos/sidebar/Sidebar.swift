import Foundation

// Read bookmark metadata only: do not resolve URLs or mount volumes.
while let line = readLine() {
    guard let data = Data(base64Encoded: line),
          let values = URL.resourceValues(forKeys: [.pathKey], fromBookmarkData: data),
          let path = values.path,
          let json = try? JSONSerialization.data(withJSONObject: [path]),
          let output = String(data: json, encoding: .utf8) else {
        print("null")
        continue
    }
    print(output)
}
