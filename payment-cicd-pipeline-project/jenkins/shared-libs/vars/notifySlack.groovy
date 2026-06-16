#!/usr/bin/env groovy
// ============================================================
//  Shared Library: notifySlack.groovy
//  Author: Venkatesh Nagelli | HCL Technologies
// ============================================================

def send(String message, String color = "good") {
    def colorMap = [
        "good"    : "#36a64f",
        "warning" : "#ff9900",
        "danger"  : "#e01e5a",
        "info"    : "#0078d4"
    ]
    def hexColor = colorMap[color] ?: color

    slackSend(
        channel: "#payments-cicd",
        color: hexColor,
        message: message,
        tokenCredentialId: 'slack-payments-token',
        blocks: [
            [
                type: "section",
                text: [type: "mrkdwn", text: message]
            ],
            [
                type: "context",
                elements: [[
                    type: "mrkdwn",
                    text: "Pipeline: <${BUILD_URL}|#${BUILD_NUMBER}> | Branch: `${env.BRANCH_NAME}` | ${new Date().format('yyyy-MM-dd HH:mm:ss')} UTC"
                ]]
            ]
        ]
    )
}

return this
