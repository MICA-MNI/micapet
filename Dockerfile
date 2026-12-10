FROM debian:bullseye-slim

USER root

# ==========================================
# 1. Environment Variables & Paths
# ==========================================
ENV DEBIAN_FRONTEND=noninteractive \
    LC_ALL=C \
    FREESURFER_HOME="/micapet/freesurfer" \
    ANTSPATH="/opt/ants" \
    AFNIPATH="/opt/AFNI" \
    CONDA_DIR="/opt/conda" \
    GOVERSION=1.25.4 \
    OS=linux \
    ARCH=amd64 \
    GOPATH="/root/go" \
    VTK_DEFAULT_OPENGL_WINDOW='vtkOSOpenGLRenderWindow' \
    MESA_GL_VERSION_OVERRIDE=3.3 \
    MICA_PET_VERSION="v.beta.0.1"

ENV PATH="${CONDA_DIR}/bin:${FREESURFER_HOME}/bin:${FREESURFER_HOME}/mni/bin:${ANTSPATH}/bin:${AFNIPATH}:/usr/local/go/bin:${GOPATH}/bin:${PATH}"

# ==========================================
# 2. System Dependencies
# ==========================================
RUN sed -i 's|http://deb.debian.org/debian-security|http://archive.debian.org/debian-security|g; s|http://deb.debian.org/debian|http://archive.debian.org/debian|g' /etc/apt/sources.list \
    && echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99no-check-valid-until \
    && apt-get update -qq \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl unzip wget bzip2 git \
        bc perl tcsh nano file dc python3 python3-pip \
        libgomp1 libxmu6 libtiff5 libxt6 libglu1-mesa-dev \
        libgl1-mesa-dri libgl1-mesa-dev libxft2 libxinerama1 \
        libxcursor1 libxrandr2 libxrender1 libice6 \
        libfontconfig1 libfreetype6 libopenblas0 \
        build-essential libseccomp-dev pkg-config uidmap fakeroot \
        tzdata squashfs-tools dh-apparmor cryptsetup libgpgme11-dev \
        libssl-dev uuid-dev xvfb x11-utils \
        connectome-workbench fuse3 fuse-overlayfs squashfuse fuse2fs gocryptfs \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# ==========================================
# 3. Install Go & Apptainer (1.2.4)
# ==========================================
RUN wget -q -O /tmp/go.tar.gz https://dl.google.com/go/go${GOVERSION}.${OS}-${ARCH}.tar.gz \
    && tar -C /usr/local -xzf /tmp/go.tar.gz \
    && rm -f /tmp/go.tar.gz

RUN git clone --depth 1 --branch v1.2.4 https://github.com/apptainer/apptainer.git /usr/local/src/apptainer \
    && cd /usr/local/src/apptainer \
    && ./mconfig --without-suid \
    && make -C builddir \
    && make -C builddir install \
    && rm -rf /usr/local/src/apptainer

# ==========================================
# 4. Process Context Resources (AFNI, ANTs, LamaReg)
# ==========================================
COPY resources/ /tmp/resources/

RUN curl -fsSL -o /tmp/ants.zip https://github.com/ANTsX/ANTs/releases/download/v2.4.3/ants-2.4.3-centos7-X64-gcc.zip \
    && unzip -q /tmp/ants.zip -d /opt \
    && mv /opt/ants-2.4.3 "$ANTSPATH" \
    && rm -f /tmp/ants.zip

RUN mkdir -p "$AFNIPATH" \
    && if [ -d /tmp/resources/AFNI ]; then mv /tmp/resources/AFNI/* "$AFNIPATH"/; fi \
    && chmod -x "$AFNIPATH"/3dresample 2>/dev/null || true \
    && chmod +x "$AFNIPATH"/3dresample

# ==========================================
# 5. Conda Environment Setup
# ==========================================
RUN curl -fsSL -o /tmp/miniconda.sh https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh \
    && bash /tmp/miniconda.sh -b -p "$CONDA_DIR" \
    && rm -f /tmp/miniconda.sh

COPY environment.yml /tmp/environment.yml

RUN conda tos accept --override-channels --channel https://repo.anaconda.com/pkgs/main \
    && conda tos accept --override-channels --channel https://repo.anaconda.com/pkgs/r \
    && conda env create -n mica-pet -f /tmp/environment.yml \
    && mkdir -p "$CONDA_DIR/envs/mica-pet/lib/python3.10/site-packages/lamareg/scripts/models" \
    && if [ -d /tmp/resources/lamareg ]; then mv /tmp/resources/lamareg/* "$CONDA_DIR/envs/mica-pet/lib/python3.10/site-packages/lamareg/scripts/models/"; fi \
    && conda clean -a -y \
    && rm -rf /tmp/environment.yml /tmp/resources

# ==========================================
# 6. Copy Application
# ==========================================
WORKDIR /app
COPY . /app

RUN chmod +x /app/run.py \
    && rm -rf /app/resources/AFNI

ENTRYPOINT ["conda", "run", "--no-capture-output", "-n", "mica-pet", "python", "/app/run.py"]