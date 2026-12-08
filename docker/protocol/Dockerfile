FROM swift:6.0

WORKDIR /app

COPY docker/protocol/Package.swift ./Package.swift
COPY bridge/Sources/DomyosProtocol ./Sources/DomyosProtocol
COPY bridge/Tests/DomyosProtocolTests ./Tests/DomyosProtocolTests

CMD ["swift", "test", "--scratch-path", "/tmp/build"]
