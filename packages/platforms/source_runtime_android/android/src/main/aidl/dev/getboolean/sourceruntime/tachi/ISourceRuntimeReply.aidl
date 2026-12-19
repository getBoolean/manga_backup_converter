package dev.getboolean.sourceruntime.tachi;

import dev.getboolean.sourceruntime.tachi.FramePayload;

oneway interface ISourceRuntimeReply {
    void onStarted(String error);
    void onFrame(in FramePayload frame);
    void onLog(String line);
    void onExit(int code);
}
