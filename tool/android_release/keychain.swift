import Foundation
import Security
import AppKit

// Build this helper outside the repository and reuse the same binary for keychain access.
let service = "com.yxcod.bigchat.android.release"
let account = "bigchat"
let home = FileManager.default.homeDirectoryForCurrentUser.path
let store = home + "/BigChatKeys/bigchat-official.jks"
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
func prompt(_ title: String) -> String {
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = "全信正式签名"
    alert.informativeText = title + "\n仅在此 Mac 验证 bigchat-official.jks，验证后保存到登录钥匙串。"
    let field = NSSecureTextField(frame: NSRect(x: 0,y: 0,width: 310,height: 25))
    alert.accessoryView = field
    alert.window.initialFirstResponder = field
    alert.addButton(withTitle:"验证并保存")
    alert.addButton(withTitle:"取消")
    guard alert.runModal() == .alertFirstButtonReturn, !field.stringValue.isEmpty else { fail("已取消") }
    return field.stringValue
}
func run(_ executable: String, _ args: [String], _ env: [String:String], quiet: Bool=false) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: executable)
    p.arguments = args
    p.environment = ProcessInfo.processInfo.environment.merging(env) { _, new in new }
    if quiet {
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
    }
    do { try p.run(); p.waitUntilExit(); return p.terminationStatus } catch { fail("无法启动本地命令") }
}
let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword,
    kSecAttrService as String:service, kSecAttrAccount as String:account]
let args = Array(CommandLine.arguments.dropFirst())
if args == ["setup"] {
    let password = prompt("请输入正式密钥库密码")
    var env = ["BIGCHAT_STORE_PASSWORD": password, "BIGCHAT_KEY_PASSWORD": password]
    let tool = "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"
    let keyArgs = ["-keystore",store,"-alias",account,"-storepass:env","BIGCHAT_STORE_PASSWORD"]
    if run(tool, ["-list"] + keyArgs,env,quiet:true) != 0 { fail("密钥库验证失败，请检查密码和路径") }
    let verify = ["-certreq","-keypass:env","BIGCHAT_KEY_PASSWORD"] + keyArgs
    if run(tool,verify,env,quiet:true) != 0 {
        env["BIGCHAT_KEY_PASSWORD"] = prompt("请输入与库密码不同的密钥密码")
        if run(tool,verify,env,quiet:true) != 0 {fail("密钥验证失败")}
    }
    let data = try JSONSerialization.data(withJSONObject:env)
    var item = query
    item[kSecValueData as String] = data
    var status = SecItemAdd(item as CFDictionary,nil)
    if status == errSecDuplicateItem {
        status = SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
    }
    if status != errSecSuccess {fail("钥匙串写入失败 \(status)")}
    print("密钥及口令已验证，保存成功")
} else if args.first == "build" {
    var read = query
    read[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(read as CFDictionary,&value) == errSecSuccess,
          let data = value as? Data,
          let env = try JSONSerialization.jsonObject(with:data) as? [String:String] else { fail("请先运行 setup") }
    exit(run("/usr/bin/env",["flutter","build","apk","--flavor","official","--release","--no-pub","--split-per-abi","--target-platform","android-arm64"] + Array(args.dropFirst()),env))
} else { fail("使用 setup 或 build") }
