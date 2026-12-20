"""Accounts and the in-memory book that holds them."""


class Account:
    def __init__(self, account_id, owner, balance=0):
        self.account_id = account_id
        self.owner = owner
        self.balance = balance
        self.history = []

    def record(self, entry):
        self.history.append(entry)


class Book:
    def __init__(self):
        self._accounts = {}

    def open(self, account_id, owner, balance=0):
        if account_id in self._accounts:
            raise KeyError("account exists: %s" % account_id)
        account = Account(account_id, owner, balance)
        self._accounts[account_id] = account
        return account

    def get(self, account_id):
        return self._accounts[account_id]

    def all(self):
        return [self._accounts[key] for key in sorted(self._accounts)]
