"""Inventory records."""

from dataclasses import dataclass


@dataclass
class Item:
    sku: str
    name: str
    qty: int
    location: str = "main"

    def __post_init__(self):
        if not self.sku:
            raise ValueError("sku is required")
        if self.qty < 0:
            raise ValueError("qty cannot be negative")
