from abc import ABC, abstractmethod


class BaseScene(ABC):
    def __init__(self, config: dict, fetcher):
        self.config  = config
        self.fetcher = fetcher

    @abstractmethod
    def render(self, display) -> None: ...

    def should_show(self) -> bool:
        return True
