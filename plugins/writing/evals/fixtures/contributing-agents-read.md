# Contributing

First of all, thank you so much for your interest in contributing to this project! We are really very happy that you are here. This document tries to explain, in some detail, what it is that you will need to do in order to get a change merged, and it is also read by the coding agents that we use, so it is worth keeping it up to date.

Before you do anything else at all, you should make sure that you have Python 3.12 installed on your machine, because older versions are, unfortunately, not supported. Once that has been taken care of, you can go ahead and run `make setup`, which will basically install everything that is needed. It should also be mentioned that, before opening a pull request, it is really quite important to run `make check`, since the CI will actually fail if it does not pass.

When it comes to getting your change merged, please be aware that every pull request needs 2 approvals. Please also note that `main` is frozen every Thursday for the weekly release, so nothing can be merged on that day. Finally, if you happen to get stuck at any point, please do not hesitate to ask in the #dev-help channel.
