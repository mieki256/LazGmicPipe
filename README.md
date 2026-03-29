<!-- -*- encoding: utf-8 -*- -->

LazGmicPipe
===========

G'MIC CLIを呼び出すLazarus製GUIアプリのサンプル

Description / 説明
------------------

G'MIC CLI(gmic.exe)に標準入出力経由で画像データを渡して、画像フィルタ処理結果を表示するLazarus製アプリのサンプル。

画像ファイルに対してG'MICフィルタを使いたいなら、スタンドアロンで動作する G'MIC-Qt を利用すれば済みますので、このアプリの存在価値は無いです。

これはあくまで、G'MIC CLI のようなコマンドラインツールに標準入出力を経由して画像データを渡し、フィルタ処理ができるのか実験するためのサンプルです。

Screenshots / スクリーンショット
--------------------------------

![lazgmicpipe_ss01.png](./screenshots/lazgmicpipe_ss01.png)

Requirement / 依存関係
----------------------

* Lazarus 4.4 + FPC 3.2.2 x86_64-win64-win32/win64
* G'MIC CLI 3.7.4 (gmic_3.7.4_cli_win64.zip)

[G'MIC - GREYC's Magic for Image Computing: A Full-Featured Open-Source Framework for Image Processing - Download](https://gmic.eu/download.html)

Environment / 動作確認環境
--------------------------

* Windows11 x64 25H2

Usage / 使い方
--------------

1. LazGmicPipe.exe を実行。
2. Open Image ボタンをクリックして画像を読み込む。
3. G'MIC CLI が置かれているディレクトリを指定。
4. G'MIC CLI に与えるコマンドを選ぶ。
5. Execute ボタンをクリックするとフィルタ処理が実行される。

License / ライセンス
--------------------

[MIT](https://opensource.org/licenses/MIT)


Author / 作者名
---------------

[mieki256](https://github.com/mieki256)

