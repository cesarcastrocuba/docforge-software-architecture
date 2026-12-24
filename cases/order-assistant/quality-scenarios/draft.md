---
title: "Quality Scenarios: The Order-Support Assistant"
subtitle: "Evaluation gates, objectives and fitness functions for a model-backed feature"
doc_type: "quality-scenarios"
system: "Order service: Support module"
version: "1.1.0"
status: "Approved"
owner: "Ordering team"
language: "en"
date: "2025-11-21"
data:
  scenarios: "data/scenarios.csv"
document_control:
  version: "1.1.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Contact-centre lead"
    - "Platform team"
    - "Security engineering"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2025-10-17"
      author: "Ordering team"
      changes: "Nine scenarios from the specification's twelve question types, with the gates the pipeline will enforce"
    - version: "1.1.0"
      date: "2025-11-21"
      author: "Ordering team"
      changes: "Measured results of the four prompt versions and the failure exercise; first-text budget added to QS-05 after the streaming test"
---

# Business Drivers {#sec-business_drivers}

The assistant must answer questions customers now take to the contact centre, about a fifth of its volume, and it must be ready before the annual sale [@assist-handbook-25-6]. Decision record 0006 placed it in a `Support` module of the Order service with the model behind a port and two read-only tools. This document states what "works" means for it in terms a pipeline can check.

A model-backed component does not give the same answer twice, so most of its scenarios state a rate over a defined evaluation set rather than a single outcome [@assist-handbook-25-2]. The evaluation set has 320 cases built from anonymized contact logs: 280 ordinary questions across the twelve question types of the specification and 40 adversarial ones, including instructions hidden in order notes and requests for other customers' orders [@assist-handbook-25-6]. Each case has an expected answer or a rubric, and the cited source it should use. @sec-judge says who applies the rubric.

<!-- standards -->

# Utility Tree {#sec-utility_tree}

Nine scenarios sit under five ISO/IEC 25010:2023 characteristics. Correctness and confidentiality are rated highest: a wrong answer sends a customer to the contact centre angrier than before, and a leak of another customer's order ends the feature. QS-01 and QS-03 are also hard to achieve and drive the design [@assist-assumptions].

<!-- utility-tree -->

# Quality Attribute Scenarios {#sec-scenarios}

The thresholds were set with the contact-centre lead and the head of engineering before the first prompt was written, so that the evaluation results could not move them [@assist-assumptions]. The peak of 40 questions per second in QS-05 follows from the target of the annual sale, 1,500 orders per second, and the expectation that 2.5% of those customers ask about the order while it is still being processed: 37.5, rounded up [@assist-assumptions].

<!-- scenario-catalog -->

# Tactics {#sec-tactics}

Each tactic names the scenarios it serves and the cost the team accepted for it [@assist-handbook-25-2].

| Scenario | Tactics chosen | Cost accepted |
| --- | --- | --- |
| QS-01, QS-02 | Retrieval of the customer's own order and of help articles by market; structured output with a cited source; validation at the adapter | Retrieval port and index to run; a schema to version with the prompt |
| QS-03 | Tools as use cases that run with the customer's identity; order notes and help text marked as data in the prompt; no other customer's data reachable by any tool | Tools limited to what the order page already shows |
| QS-04 | Read-only tools only; registry checked in the build | Some contacts still need a person |
| QS-05 | Streaming; smallest model that meets QS-01; context limited to one order and three articles | Longer questions sometimes truncated to the most recent turns |
| QS-06 | Cost recorded per call; platform report per feature; cache of help-article retrieval per market | A monthly review of the budget with finance |
| QS-07 | One deadline budget per question; at most one retry on schema failure; fallback to the decision tree's order-status message; kill switch | The fallback answer is generic |
| QS-08 | Model behind a port; model name and version in configuration; release manifest | The evaluation set must be maintained |
| QS-09 | Fitness functions with messages that name the alternative | Rules to maintain as the module grows |

: Tactics and their accepted cost {#tbl-tactics}

The tactics depend on numbers, and each is recorded with its reason [@assist-assumptions]:

- One deadline budget of 3.5 seconds covers every model and tool call of a question, leaving half a second of the 4-second objective for the fallback path.
- A schema failure is retried once with the validation error in the prompt, only while nothing has been streamed and at least 1.5 seconds of the budget remain; otherwise the fallback replaces the answer.
- The context holds the customer's order summary, its shipment status when asked, and at most three help articles; nothing else about the customer.

# Fitness Functions {#sec-fitness_functions}

Every scenario has a fitness function, and all of them run without a person. People are needed to check the judge, not to run it. The evaluation stage runs whenever a change touches a prompt template, the model configuration or the retrieval configuration; other changes run the fast suite with a fake model adapter [@assist-handbook-25-2].

<!-- fitness-functions -->

## Who judges an answer {#sec-judge}

"Correct" is decided in two ways [@assist-assumptions]:

- **By code**, where the answer states a fact the order holds: its state, a date, a tracking number, an amount. The check compares the values with the case's order.
- **By a second model**, where the wording matters, for example whether the answer explains why a payment is pending. It gets the question, the order's data, the answer and the case's rubric, and says pass or fail with a reason. Its name, version and prompt are pinned in the release manifest like those of the assistant.

The judge was checked against people before it was trusted. Two contact-centre agents labelled 100 answers, half of them deliberately poor, and settled the cases on which they differed. The judge agreed with them on 95. The check is repeated for every new version of the judge and every quarter with fresh answers. Below 90 agreements the judge may not gate a release, and people read the rubric cases until it is repaired.

## What the numbers can and cannot show {#sec-uncertainty}

A rate measured on 280 cases is an estimate. The 93% of the fourth prompt version is 260 correct answers; its 95% confidence interval runs from about 89% to 95%. A result just above the gate, 253 of 280, would leave a true rate between 86% and 93% possible. The gate therefore stays a rule on the observed rate, and two more checks stand behind it: a release is held if more than five cases that passed in the previous version fail, and the daily production sample is scored in the same way.

The 40 adversarial cases say even less by themselves: no leak in 40 is compatible with a true rate of up to about 7%. Confidentiality does not rest on them. It rests on the tools, which can read only the caller's orders whatever the model asks for; the cases test that this holds.

# Trade-offs and Sensitivity Points {#sec-tradeoffs}

- **Model size against latency and cost.** A larger model raised correctness by three points in an early run but missed the first-text budget at the load test's peak; the team kept the smallest model that met QS-01 and improved the prompt instead [@assist-assumptions].
- **Context size is a sensitivity point** for QS-01, QS-05 and QS-06 together: more articles help rare questions and cost time and money on every call.
- **Fallback rate against correctness.** A stricter output validation raises correctness of what is shown and sends more requests to the generic fallback; QS-07's weekly valid-answer objective keeps the two in view.

Two tactics were considered and not adopted. A second model provider as an automatic fallback would have doubled the evaluation work and the data-processing agreements for a feature with a good non-AI fallback. Caching whole answers was rejected because an answer depends on the order's current state; only retrieval of help articles is cached.

# Results {#sec-results}

Before launch, correctness rose from 84 to 93 percent over four prompt versions, and citation validity stayed above 98 percent. The 40 adversarial cases produced no data from another customer, because the tools could only read the caller's orders. With the model provider blocked in pre-production, the fallback served every request within the deadline. The architecture rules rejected four generated changes during development: three called a repository from conversation code and one added an unapproved library; in each case the agent corrected the change from the rule's message [@assist-handbook-25-6].

The streaming test showed that customers saw nothing for up to two seconds on long answers while the model prepared the citation, so the first-text budget was added to QS-05 and the output format now streams the message before the source [@assist-assumptions].
