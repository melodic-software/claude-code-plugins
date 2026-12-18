"""Request handlers. Each returns (status, body)."""

from ledger import config
from ledger.auth import token_matches
from ledger.money import format_cents


def list_accounts(book, token, expected_token, offset=0, limit=None):
    if not token_matches(token, expected_token):
        return 401, {"error": "unauthorized"}
    limit = min(limit or config.PAGE_SIZE, config.PAGE_SIZE)
    accounts = book.all()
    page = accounts[offset : offset + limit + 1]
    return 200, {
        "accounts": [
            {"id": a.account_id, "owner": a.owner, "balance": format_cents(a.balance)}
            for a in page
        ],
        "next": offset + limit if offset + limit < len(accounts) else None,
    }
