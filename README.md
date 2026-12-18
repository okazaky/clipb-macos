# clipb for macOS

A local clipboard history app for macOS 14 and later, based on [Maccy](https://github.com/p0deje/Maccy). Search recent copies, pin frequently used text, save items in categories, or queue several copies and paste them in order.

## 使い方

メニューバーのアイコンか **⌘⇧V** で履歴を開きます。履歴を検索して項目を選ぶと、元のアプリで再利用できます。通常のコピー操作は引き続き使えます。

| 操作 | 初期設定 |
| --- | --- |
| 履歴を開く | ⌘⇧V |
| 連打で開く | ⌘を押したまま、0.45秒以内にCを2回 |
| キューの開始・終了 | ⌃⌘C |
| キューの次の項目を貼り付ける | ⌃⌘V |
| 先頭を飛ばす | ⌃⌘S |
| キューを空にする | ⌃⌘K |

Cの連打を使う場合は履歴上部の **Enable double ⌘C** を押し、システム設定の「プライバシーとセキュリティ」→「入力監視」でclipbを許可します。macOSから再起動を求められた場合はアプリを再起動してください。自動貼り付けを使う場合は、別途アクセシビリティの許可が必要です。

## Build from source

Use a Mac with Xcode 26 or newer. The project includes an Icon Composer asset and pins its Swift packages. Package resolution uses the network. No personal signing team is configured.

```sh
git clone https://github.com/okazaky/clipb-macos.git
cd clipb-macos
xcodebuild -project Maccy.xcodeproj -scheme clipb -configuration Release \
  -derivedDataPath build -onlyUsePackageVersionsFromResolvedFile build
```

Copy `build/Build/Products/Release/clipb.app` to Applications and launch it there. Local builds use ad hoc signing. macOS may ask for permissions again after a rebuild. The original Xcode project and module names remain `Maccy`.

Open history with **⌘⇧V** or the menu bar icon. For double ⌘C, choose **Enable double ⌘C** and grant Input Monitoring to clipb. Hold Command and press C twice within 450 ms. The listener observes key events without suppressing the normal copy action. Each press may still copy the current selection. Automatic paste requires Accessibility permission.

## Privacy

History is stored locally in the app sandbox. It is not an encrypted password vault. Apps do not always mark sensitive copies. App exclusions use the frontmost app at polling time and can miss fast app switches. Quit clipb before copying secrets. System Shortcuts can retrieve history if you choose to use those actions. See [SECURITY.md](SECURITY.md) for the permission model and reporting instructions.

## Test

Run `bash ShortcutTests/check.sh` to test double-press detection without generating keyboard input. For an end-to-end check, use a disposable account and non-sensitive text. Verify that one ⌘C copies normally, two presses open the panel, a held C does not trigger it, and the regular shortcut works with Input Monitoring disabled. The Xcode integration tests can change the system clipboard.

## License

[MIT](LICENSE). This independent project builds on [Maccy](https://github.com/p0deje/Maccy/tree/d994f91f11e4836d155f41119577237ce7d9d5b4) by Alex Rodionov. Its copyright notice is preserved. Swift packages retain their respective licenses.
