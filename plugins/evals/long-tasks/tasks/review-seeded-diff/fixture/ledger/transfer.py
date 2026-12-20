"""Moving money between accounts."""


class InsufficientFundsError(Exception):
    pass


def transfer(book, source_id, target_id, cents):
    if cents <= 0:
        raise ValueError("transfer amount must be positive")
    source = book.get(source_id)
    target = book.get(target_id)
    if source.balance < cents:
        raise InsufficientFundsError(source_id)
    source.balance -= cents
    target.balance += cents
    source.record(("out", target_id, cents))
    target.record(("in", source_id, cents))
