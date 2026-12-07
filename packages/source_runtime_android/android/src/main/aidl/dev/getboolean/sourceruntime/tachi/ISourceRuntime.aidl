package dev.getboolean.sourceruntime.tachi;

import dev.getboolean.sourceruntime.tachi.FramePayload;
import dev.getboolean.sourceruntime.tachi.ISourceRuntimeReply;

interface ISourceRuntime {
    int[] hello();
    oneway void openWorker(String argsJson, ISourceRuntimeReply replyTo);
    oneway void sendFrame(in FramePayload frame);
}
