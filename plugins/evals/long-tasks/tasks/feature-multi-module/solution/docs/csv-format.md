# CSV format

One header row, `sku,name,qty,location,reorder_level`, then one row per item. `qty` and
`reorder_level` are non-negative integers and may carry thousands commas. A file with the older
`sku,name,qty,location` header still loads, with every reorder level 0. Rows are written sorted
by SKU, always with five columns.
