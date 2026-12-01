# 品質チェックの記録（QUALITY_CHECKLIST.md に従う）

## プロジェクト（ラウンド0）

- 技術：Swift 5 / SwiftUI、iOS 17 以上（iPhone）。エンジンは Swift Package（LukkoKit）、画面は LukkoApp、ウィジェットは LukkoWidget
- ビルド・テスト（Mac が手元に無いので GitHub Actions の native.yml で回す）
  - kit：`swift test`（LukkoKit の単体試験と、Web 版と同じかを見る正解表の試験）
  - app：`xcodebuild build -configuration Release -sdk iphoneos`（Release ビルド）と、`xcodebuild test`（画面の試験、シミュレーター）
- Lint：SwiftLint などの静的解析は入れていない。コンパイラの警告とエラーで代える
- 機能：ログイン・アカウントなし／課金あり（応援の消耗型 3 つ。機能は増えない）／広告なし／解析なし／通信は App Store の課金と iCloud（キー値）の同期だけ／権限はカレンダー（読み書き）と通知／日本語のみ
- 対象外にした項目（このアプリに無いもの）
  - D-5：アカウントが無い
  - S-4・S-6：ログイン情報もサーバーも無い
  - S-8：WebView が無い
  - K-4・K-5：定期購読も広告も無い
  - R-1・R-2：自分で通信していない（課金と iCloud は OS 任せ）
  - O-2：クラッシュ検知の SDK は入れない約束（解析なし）。提案にも書かない

---

## ラウンド1（2026-12-02・差分モード）

- 基準のコミット：d293ee2（2.4 を作り始める前）→ 見た時点：fd02e49
- 変えたファイル：EngineDecideCand.swift（新）、EngineDeadline.swift（新）、DetailCore.swift、ShareCore.swift、ShareCardDraw.swift、NoticesCore.swift、MonthScreen.swift、ListScreen.swift、DetailScreen.swift、ShareScreen.swift、AppModel.swift、project.yml、試験 2 つ（新）、正解表 share.json

| ID | 結果 | 根拠 | 対応 |
|---|---|---|---|
| B-1 | OK | Actions run 46677618523（fd02e49）の app：Release ビルド success | — |
| B-2 | OK | 同 run の kit・app のログを変えたファイル名で `warning:` を検索して 0 件。SwiftLint は未導入 | Lint を入れるかは提案に |
| B-3 | OK | 同 run：kit success（swift test 全部）、app success（画面の試験全部） | — |
| B-4 | OK | DecideCandTests（5 件）・DeadlineTests（4 件）を足した。共有の文は正解表 share.json で見ている | — |
| B-5 | OK | 差分の追加行を `TODO`・`FIXME`・`print(` で検索して 0 件 | — |
| F-1 | NG | EngineDecideCand.swift の restorableCandidates：同じ候補の「無くなった」を全部戻すので、決める前に自分で無くなったにした候補まで戻る（決めた仕様は「片づけた候補」だけ） | 直す（保存の形は変えずに、一押しで決めたときの updatedAt で見分ける） |
| F-2 | OK | extendAskBy は選べる日数（extendChoices）以外を受け付けない。decideCandidate は「まだ」かつ候補だけ | — |
| F-3 | OK | 決めるとすぐ候補のまとめ表示（candFocus）を消すので、2 回目は押せない。restoreCandidates は 2 回目は戻すものが無く何もしない（DecideCandTests） | — |
| F-4 | NG | 期限をのばすで年をまたぐ場合の試験が無い（DeadlineTests は 12月の中だけ） | 試験を足す |
| F-5 | OK | 差分の追加行を `try!`・`as!`・`!.`・`]!` で検索して 0 件 | — |
| F-6 | OK | 差分に `catch` が無い | — |
| F-7 | OK | MonthScreen の confirmationDialog：やめる・外を押すと candPick を空に。「開く」は openFor で詳細へ（戻るはいつもの detailBack） | — |
| R-5 | OK | 待ち（later）の中は `[weak self]`（EngineDecideCand.swift） | — |
| R-6 | OK | エンジンは MainActor の AppModel から呼ぶ。重い処理は足していない | — |
| D-1・D-2 | OK | 保存の形は変えていない（status・askBy・updatedAt は前からある項目） | — |
| U-2 | OK | 決める・候補に戻す・期限をのばすは、どれも下の帯の「元に戻す」で戻せる（試験あり） | — |
| U-4 | 要人間確認 | 色は明るい・暗いの両方を用意。実機のダークモードで見る | — |
| U-7 | NG | MonthScreen の「期限切れ N」の札は高さ約 26pt（押せる所が 44pt に足りない） | 見た目を変えずに、押せる所だけ広げる |
| U-8 | 要人間確認 | 文字の大きさは、アプリ全体と同じく固定（設定の「予定の文字の大きさ」で拡大） | — |
| P-4 | NG | MonthScreen：帯ごとに `deadline(id:)` で予定を探す（帯の数×予定の数） | 週ごとに 1 回だけ数える（deadlineMap） |
| A-1 | OK | 帯の札は読み上げから外し、上の札に「決める期限切れ N件」の読み上げを付けた。「候補に戻す」は字のあるボタン | — |
| A-2 | NG | 上の札の字 #D8574A（期限切れ）・#E0901B（もうすぐ）は、明るい地との比が約 3.5:1・2.3:1（4.5:1 に足りない） | 字の色を明るい画面・暗い画面で分ける |
| A-3 | OK | 期限切れ＝「!」、もうすぐ＝砂時計で、形でも分かる。上の札は字でも言う | — |
| O-1 | OK | 差分に `print(`・デバッグ用の表示なし | — |
| S-1・S-3 | OK | 差分の追加行を `key`・`secret`・`token`・`password`・`http://` で検索して 0 件 | — |
| V-1〜V-3 | 対象外 | 権限は足していない | — |
| K-1〜K-3 | 対象外 | 課金は触っていない | — |

### ラウンド1で直したこと
- F-1：「候補に戻す」は、一押しで決めたときに片づけた候補だけを戻す。決めた予定と片づけた候補に付く同じ updatedAt で見分ける。保存の形は変えない。決めたあとで予定を書き換えたときは、戻せない（ボタンを出さない）
- F-4：年をまたいで期限をのばす試験を足した（12月28日＋1週間＝2027年1月4日）
- U-7：「期限切れ N」の札の、押せる所だけを上下に 9pt ずつ広げた（見た目は同じ）
- P-4：週ごとに deadlineMap を 1 回だけ作って、帯はそれを引く
- A-2：上の札の字の色を分けた。明るい画面は #B23A2E・#9A5B00、暗い画面は #FF8A7E・#F2B154（どれも 4.5:1 以上）。帯の札の橙の地も #C77A0A に濃くした（白い記号が 3:1 以上）
- 試験：候補に戻すの範囲（自分で無くなったにした候補は戻さない・書き換えたら出さない）、deadlineMap
