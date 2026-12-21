; 從 1 加到 10。main 的回傳值就是答案：停機後 Output 會印出
; "main returned fix 55"。
;
; 這裡用 while 和 set! 寫迴圈，不用配置記憶體。
; 用 named let（(let loop ((i 1)) ...)）也可以，但 loop 用到外面的 n 時
; 會變成 closure，要 heap，見 lists.lisp。

(define (sum-to n)
  (let ((i 1) (acc 0))
    (while (<= i n)
      (set! acc (+ acc i))
      (set! i (+ i 1)))
    acc))

(define (main)
  (sum-to 10))
