package com.resumebuilder.app.ai

import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.ResumeDocument

object AiContext {
    /** A compact text version of the resume, capped so requests stay small. */
    fun text(resume: Resume, limit: Int = 1800): String {
        val doc = ResumeDocument(resume)
        val lines = mutableListOf<String>()
        if (doc.name.isNotEmpty()) lines += "Name: ${doc.name}"
        if (doc.headline.isNotEmpty()) lines += "Headline: ${doc.headline}"
        for (block in doc.blocks) {
            lines += "${block.title}:"
            for (node in block.nodes) when (node) {
                is ResumeDocument.Node.Entry -> lines += "- " + listOfNotNull(node.title.ifEmpty { null }, node.subtitle).joinToString(", ")
                is ResumeDocument.Node.Paragraph -> lines += node.text
                is ResumeDocument.Node.Bullet -> lines += "  * " + node.text
            }
        }
        return lines.joinToString("\n").take(limit)
    }
}
