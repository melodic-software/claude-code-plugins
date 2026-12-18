"""Inventory records."""

from dataclasses import dataclass


@dataclass
class Item:
    sku: str
    name: str
    qty: int
    location: str = "main"
    reorder_level: int = 0

    def __post_init__(self):
        if not self.sku:
            raise ValueError("sku is required")
        if self.qty < 0:
            raise ValueError("qty cannot be negative")
        if self.reorder_level < 0:
            raise ValueError("reorder_level cannot be negative")
