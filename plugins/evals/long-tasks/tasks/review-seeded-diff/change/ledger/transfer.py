"""Moving money between accounts."""


class InsufficientFundsError(Exception):
    pass


def transfer(book, source_id, target_id, cents, fee=0):
    """Move cents from source to target; the source also pays fee to the house."""
    if cents <= 0:
        raise ValueError("transfer amount must be positive")
    if fee < 0:
        raise ValueError("fee cannot be negative")
    source = book.get(source_id)
    target = book.get(target_id)
    if source.balance < cents:
        raise InsufficientFundsError(source_id)
    source.balance -= cents + fee
    target.balance += cents
    source.record(("out", target_id, cents))
    if fee:
        source.record(("fee", None, fee))
    target.record(("in", source_id, cents))
