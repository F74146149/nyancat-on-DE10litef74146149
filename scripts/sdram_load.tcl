# SDRAM 資料灌入腳本（Intel Quartus System Console / JTAG-to-Avalon Master Bridge）
#
# 用途：燒完含 SDRAM Controller IP 與 JTAG-to-Avalon Master Bridge 的 .sof 後，
#       透過 DE10-Lite 現有的 USB-Blaster，把 scripts/badapple_pack.py 產生的 .bin
#       直接寫進 SDRAM，並讀回開頭的 frame_count 驗證寫入成功。
#       灌完後按下板子上的 KEY0（硬體 reset）即可開始播放。
#
# 用法（在專案根目錄執行）：
#   system-console --script=scripts/sdram_load.tcl build/badapple.bin
#   system-console --script=scripts/sdram_load.tcl build/badapple.bin 0x00000000
#
# 參數：
#   argv[0]：要寫入的 .bin 檔路徑（預設 build/badapple.bin）
#   argv[1]：SDRAM 在 JTAG Master 端看到的基底位址（預設 0x00000000；
#            依 Platform Designer 的位址分配調整，和 CPU 端的 0x04000000 不同）

set bin_path   "build/badapple.bin"
set sdram_base 0x00000000
set sdram_max  [expr {64 * 1024 * 1024}]

if {[info exists argv] && [llength $argv] >= 1} {
    set bin_path [lindex $argv 0]
}
if {[info exists argv] && [llength $argv] >= 2} {
    set sdram_base [lindex $argv 1]
}

if {![file exists $bin_path]} {
    puts stderr "錯誤：找不到輸入檔 $bin_path"
    exit 1
}

set file_size [file size $bin_path]
if {$file_size < 4} {
    puts stderr "錯誤：檔案太小（$file_size bytes），至少需要 4-byte header"
    exit 1
}
if {$file_size > $sdram_max} {
    puts stderr "錯誤：檔案大小 $file_size bytes 超過 SDRAM 容量 64 MB"
    exit 1
}

# 先從本機檔案讀出前 4 bytes（小端序 uint32 = frame_count），寫完後用來驗證
set fh [open $bin_path "rb"]
set hdr_bytes [read $fh 4]
close $fh
binary scan $hdr_bytes "iu" expected_frames

puts "準備寫入：$bin_path（$file_size bytes，預期 frame_count = $expected_frames）"
puts [format "目標位址：0x%08X" $sdram_base]

# 尋找 JTAG-to-Avalon Master Bridge
set masters [get_service_paths master]
if {[llength $masters] == 0} {
    puts stderr "錯誤：找不到任何 JTAG-to-Avalon Master Bridge，請確認已燒錄含 JTAG Master 的 .sof 且 USB-Blaster 已連接。"
    exit 1
}

set master_path [lindex $masters 0]
puts "使用 Master：$master_path"

set claim [claim_service master $master_path ""]

set rc [catch {
    puts "正在透過 JTAG 寫入 SDRAM..."
    master_write_from_file $claim $bin_path $sdram_base
    puts "寫入完成，正在讀回開頭 32-bit header 驗證..."

    set readback_list [master_read_32 $claim $sdram_base 1]
    set got_frames [expr {[lindex $readback_list 0] & 0xFFFFFFFF}]

    if {$got_frames != $expected_frames} {
        error [format "驗證失敗！預期 0x%08X (%d)，讀回 0x%08X (%d) — 請檢查 DRAM_CLK 相位偏移或 SDRAM IP 設定。" \
            $expected_frames $expected_frames $got_frames $got_frames]
    }

    puts [format "驗證成功！讀回 frame_count = %d (0x%08X)" $got_frames $got_frames]
    puts "請按下 DE10-Lite 上的 KEY0（reset）開始播放。"
} err_msg]

close_service master $claim

if {$rc != 0} {
    puts stderr "執行失敗：$err_msg"
    exit 1
}
