# Edge AI: Multi-task Face Recognition (Age, Gender, Expression)

## Overview

This project implements a multi-task deep learning system for facial
attribute recognition: - Age (Adult vs. Elderly) - Gender (Male
vs. Female) - Expression (Happy vs. Sad)

Designed for edge deployment on mobile devices.

## System Architecture

Two-stage pipeline: 1. Huawei ML Kit for face detection 2.
MobileNetV2-based multi-task classifier

## Datasets

-   UTKFace
-   FairFace
-   RAF-DB
-   AffectNet

## Training Strategy

-   Multi-task learning
-   Masked loss
-   Controlled sampling (1:3 train, 1:1 test)

## Performance

-   Age F1 \~0.93
-   Gender F1 \~0.90
-   Expression F1 \~0.96

## Edge Deployment

-   PyTorch → ONNX → MindSpore Lite
-   Input: 1×3×224×224

## Usage

Train: python train.py

Test: python test.py
