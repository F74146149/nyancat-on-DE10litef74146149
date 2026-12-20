; 用 cons 做一串 1..10，再加起來，main 回傳 55。
;
; cons 要從 heap 配置記憶體。IDE 沒有 OS，所以工具列的 "Lisp heap"
; 打勾時，載入前把 HP、HL 設成主記憶體的 0x14000–0x18000
; （和 lispc 的端到端測試一樣）。取消打勾再跑，第一個 cons 就會停在
; HEAP_FULL。

(define (range a b)
  (if (>= a b)
      #nil
      (cons a (range (+ a 1) b))))

(define (sum xs)
  (if (null? xs)
      0
      (+ (car xs) (sum (cdr xs)))))

(define (main)
  (sum (range 1 11)))
