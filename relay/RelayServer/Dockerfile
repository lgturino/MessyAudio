FROM ubuntu:24.04

ARG GODOT_VERSION=4.7.2
ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fSL \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" -o /tmp/godot.zip \
    && unzip /tmp/godot.zip -d /tmp \
    && mv "/tmp/Godot_v${GODOT_VERSION}-stable_linux.x86_64" /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm /tmp/godot.zip

WORKDIR /app

COPY . .

# Import project and register GDScript classes
RUN godot --headless --path /app --import

EXPOSE 9123

# Run the relay headlessly
CMD ["godot", "--headless", "--path", "/app", \
     "--script", "res://relay_server.gd", "--", "9123"]

