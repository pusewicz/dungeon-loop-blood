FROM --platform=linux/amd64 registry.gitlab.steamos.cloud/steamrt/steamrt4/sdk:4.0.20261110.268882@sha256:e40be07386a331aac273d901786891f53e335b0b999e3168b8b79d9032ec76a8
ARG BLOOD_VERSION
RUN apt-get update \
  && apt-get install -y --no-install-recommends clang libclang-rt-dev cmake ninja-build rake curl ca-certificates mesa-vulkan-drivers vulkan-validationlayers \
  && rm -rf /var/lib/apt/lists/*
ENV HOME=/opt/home
RUN mkdir -p "$HOME" \
  && curl -fsSL "https://raw.githubusercontent.com/anomalyco/blood/v${BLOOD_VERSION}/tools/install/install.sh" -o /tmp/install.sh \
  && sh /tmp/install.sh --version "${BLOOD_VERSION}" \
  && chmod -R a+rwX "$HOME"
ENV PATH="/opt/home/.blood/bin:${PATH}"
WORKDIR /game
