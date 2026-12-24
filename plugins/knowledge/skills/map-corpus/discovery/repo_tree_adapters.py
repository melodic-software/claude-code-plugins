from __future__ import annotations

from urllib.parse import quote


class ListingError(ValueError):
    pass


class GitHubTreeAdapter:
    name = "github"

    @staticmethod
    def blob_paths(listing) -> list:
        if not isinstance(listing, dict) or not isinstance(listing.get("tree"), list):
            raise ListingError("not a GitHub tree listing: no top-level 'tree' array.")
        if listing.get("truncated") is not False:
            raise ListingError(
                "the listing's 'truncated' is not false: GitHub cut the tree "
                "array short, so it is not a complete denominator. Stop and "
                "ask the user to narrow the corpus."
            )
        paths = []
        for index, entry in enumerate(listing["tree"]):
            if not isinstance(entry, dict):
                raise ListingError(f"tree[{index}] is not an object.")
            path, kind = entry.get("path"), entry.get("type")
            if not isinstance(path, str) or not path or not isinstance(kind, str):
                raise ListingError(f"tree[{index}] has no string 'path' and 'type'.")
            if kind == "blob":
                paths.append(path)
        return paths

    @staticmethod
    def seed_url(owner: str, repo: str, ref: str) -> str:
        return f"https://github.com/{owner}/{repo}/tree/{ref}"

    @staticmethod
    def base_url(owner: str, repo: str, ref: str) -> str:
        return f"https://raw.githubusercontent.com/{owner}/{repo}/{ref}/"

    @classmethod
    def resource_url(cls, owner: str, repo: str, ref: str, path: str) -> str:
        return cls.base_url(owner, repo, ref) + quote(path, safe="/")


ADAPTERS = {GitHubTreeAdapter.name: GitHubTreeAdapter}
