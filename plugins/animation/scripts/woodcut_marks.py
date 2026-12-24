#!/usr/bin/env python3
import cv2
import numpy as np

CREAM = (243, 234, 215)
INK = (20, 17, 14)


def _blank(h, w):
    return np.full((h, w, 3), CREAM, np.uint8)


def _ring(h, w, outer, thick):
    img = _blank(h, w)
    img[outer : outer + thick, :] = INK
    img[h - outer - thick : h - outer, :] = INK
    img[:, outer : outer + thick] = INK
    img[:, w - outer - thick : w - outer] = INK
    return img


def caption_panel(length=5, thick=2, n=4):
    img = _blank(300, 400)
    x, y, pw, ph = 30, 16, 120, 36
    cv2.rectangle(img, (x, y), (x + pw, y + ph), INK, 8)
    cv2.rectangle(img, (x + 16, y + 12), (x + pw - 16, y + ph - 10), INK, -1)
    sy = y + 16
    for i in range(n):
        sx = x + 24 + i * 18
        img[sy : sy + length, sx : sx + thick] = CREAM
    return img


def frame_pair(mode="tail"):
    h, w, thick = 800, 1000, 10
    a = _ring(h, w, 2, thick)
    if mode == "one":
        return a, _ring(h, w, 3, thick)
    if mode == "two":
        return a, _ring(h, w, 4, thick)
    if mode != "tail":
        raise ValueError(f"unknown frame mode {mode!r}")
    b = _ring(h, w, 3, thick)
    n = int(np.all(a == INK, axis=2).sum())
    cols = min(w, round(0.14 * n) // thick)
    b[3 : 3 + thick, :cols] = CREAM
    b[6 : 6 + thick, :cols] = INK
    return a, b
