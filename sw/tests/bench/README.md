# 效能提升 bonus 的量測程式

量硬體的 `fxmul` 比軟體乘法快多少（[spec.md](../../../docs/spec.md)「Bonus 計畫」）。同一支矩陣乘法做成兩版：

| 版本 | 乘法 | 跑在哪一版 CPU |
| --- | --- | --- |
| `before` | 呼叫 `mul.asm` 的 `bench.mul`，用移位和加法算 | `bonus-mul-before` tag（`c31f791`），沒有 `fxmul` |
| `after` | `(* a b)`，編成一條 `fxmul` | `bonus-mul-after` tag（`97cd2a2`），有 `fxmul` |

## 檔案

- `matmul.lisp`：主程式。算 16 × 16 的矩陣乘法 C = A × B，重複 256 次。元素是 −128 到 127 的亂數，像 8 位元權重的小語言模型。索引只用加法算，所以唯一的乘法在 `dot` 裡。
- `mul.asm`：軟體乘法。從最低位元開始看 `|b|`，是 1 就把 `a × 2^k` 加進答案。圈數是 `|b|` 的位元數，這裡最多 8 圈。
- `boot.asm`：開機設定（heap 在 `0x8000`–`0xEFFF`）、把答案顯示在七段。不用 OS。
- `bench.py`：從 `matmul.lisp` 產生兩版。`before` 只把 `dot` 裡的那個 `*` 換成 `mul`，其他一字不差。

## 怎麼跑

```sh
python3 sw/tests/bench/bench.py          # 在模擬器上檢查，數指令
python3 sw/tests/bench/bench.py --rtl    # 再用 tb_cpu 數拍數，約半分鐘
```

它會檢查：

- 兩版的答案都和 Python 另外算的一樣，中間沒有觸發 trap。
- `before` 的組合語言裡沒有 `fxmul`，`after` 有。

拍數是「重複 1 次」減「重複 0 次」，所以不含填矩陣和算檢查碼。`tb_cpu` 比較慢，`--rtl` 只算 C 的第一列再乘 16；每一列用到的 B 都一樣，所以工作量相同。

## 結果（2026-12-26）

算一次 16 × 16 的矩陣乘法（4,096 次乘法）：

| | `before` | `after` | 快幾倍 |
| --- | --- | --- | --- |
| 指令數（模擬器） | 928,710 | 298,774 | 3.11 |
| 拍數（`tb_cpu`） | 8,616,160 | 3,301,648 | 2.61 |
| 跑 256 次，照 25 MHz 換算 | 88.2 秒 | 33.8 秒 | 2.61 |
| 跑 256 次，**DE10-Lite 上實測** | 88 秒 | 34 秒 | 2.59 |

- 實測是 Brian 看 `LEDR0` 亮的時間量的，各量一次，精確到秒。兩版七段都顯示 `6A93AA`。
- 整個矩陣都在 `tb_cpu` 上跑過一次，沒有換算：8,605,911 和 3,291,399 拍，和上表差 0.3% 以內。`before` 也在 `c31f791` 的 RTL 上跑過，拍數完全相同。
- 倍數是整支程式的，不是單獨一條乘法的：`after` 剩下的時間大多花在讀 vector、加總和遞迴，這些兩版都一樣。
- 倍數和資料有關：`b` 的位元越多，軟體乘法跑越多圈，差得越多。

## 上板

`main_ram` 在編譯時讀 `build/hex/main.hex`，所以換程式要重新編譯。`build/hex/main.hex` 會被蓋掉，要留的話先另存。

1. 跑一次 `bench.py`，產生 `build/hex/bench/before.hex` 和 `after.hex`。
2. 改善前：用 `git worktree add ../nyancat-before bonus-mul-before` 開一份那一版的程式，把 `before.hex` 複製成那一份的 `build/hex/main.hex`，在那一份裡 `just build`、`just program`。
3. 改善後：在有 `fxmul` 的版本（`bonus-mul-after` 或更新的），把 `after.hex` 複製成 `build/hex/main.hex`，再 `just build`、`just program`。
4. 按一下 `KEY0`（reset）重新開始。`LEDR0` 亮著的時間就是矩陣乘法的時間，用手機錄影來量。
5. 做完後 `LEDR0` 熄滅，七段要顯示 `6A93AA`，`LEDR9` 亮代表停機。兩版顯示的要一樣。
6. 兩版各把 `quartus/output_files/` 的 fitter report 和 timing report 另存，報告要用。

如果七段的前兩位是 `09`，代表觸發了 UNIMPL：`after` 燒到了沒有 `fxmul` 的 CPU。
