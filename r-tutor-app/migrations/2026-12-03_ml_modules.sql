-- Adds the machine learning modules (8-15) and their 17 graded exercises.
-- The tutor chat is given learning_objective as context, so each one
-- describes the skill being practiced -- never the answer.
--
-- NOT YET APPLIED. Applying it changes every live student's progress banner
-- ("completed X of Y", "pick up in Module N"), because get_student_progress()
-- counts every row in exercises -- so apply it when the ML modules are
-- deployed, not before. Until then, the ML exercises' tutor chats can't start
-- locally (wire_tutor_chat() needs the exercise row) and their attempts aren't
-- logged; everything else in the modules works.
--
-- Safe to run twice: existing rows are left alone. Paste into the Supabase SQL
-- Editor and run.

insert into modules (module_number, title) values
  (8,  'Models that weigh and add'),
  (9,  'Models that ask yes/no questions'),
  (10, 'Neural networks: how they learn'),
  (11, 'Neural networks for images'),
  (12, 'Neural networks for sequences'),
  (13, 'Data as points in space'),
  (14, 'Training and validation'),
  (15, 'Evaluating a classifier')
on conflict (module_number) do nothing;

insert into exercises (module_id, exercise_key, title, order_index, learning_objective)
select m.module_id, v.exercise_key, v.title, v.order_index, v.learning_objective
from (values
  (8, 'module8_best_line', 'Beat lm() by hand', 1,
   'Understand what lm() does by placing a straight line through six points, computing each prediction from the line''s intercept and slope, each miss (real value minus prediction) and its square, and the total of squared misses; then move the line to bring that total close to the smallest possible, which is the line lm() finds.'),
  (8, 'module8_logistic_boundary', 'Score pixels and draw the boundary', 2,
   'Apply a fitted logistic regression by hand: compute each pixel''s score as a weighted sum plus an intercept, convert scores to probabilities with a lookup table, turn probabilities into yes/no predictions at 0.5, count the mistakes, and draw the decision boundary as the set of points where the score is exactly 0.'),
  (9, 'module9_tree_split', 'Find the best first split', 1,
   'Understand how a decision tree chooses a split: try splits in either direction on a two-feature plot, count each class on both sides, compute the mistakes when each side predicts its majority class, find the split with the fewest mistakes, and reason about what a second split could achieve.'),
  (9, 'module9_forest_vote', 'Trace a pixel and check the vote', 2,
   'Trace a data point down several small decision trees by answering each yes/no question, combine the trees'' answers by majority vote, and compute out-of-bag error by letting only the trees that did not train on each row vote on it.'),
  (10, 'module10_forward_pass', 'Push numbers through a network', 1,
   'Carry out a neural network''s forward pass by hand: compute each hidden neuron''s weighted sum from the inputs and arrow weights, apply ReLU, compute the output from the hidden values, compare with the output when ReLU is left out, and identify which neurons ReLU switches off.'),
  (10, 'module10_gradient_descent', 'Take the gradient descent steps yourself', 2,
   'Predict, then carry out, several steps of gradient descent on a one-weight loss curve: at each step compute the slope, the change (step size times slope) and the new weight, for a small and a large step size, and compare how the two behave.'),
  (11, 'module11_sepia', 'Turn the picture sepia', 1,
   'Treat an image as red/green/blue numbers and apply the same set of weights to each pixel, as one network layer does: compute new color values with a sepia recipe, rounding and capping at 255, and identify which pixels the cap affects.'),
  (11, 'module11_learn_sepia', 'Recover the sepia weights', 2,
   'Learn weights from example input-output pairs, as training does: write the lm() formula that predicts the new red value from the original red, green and blue values, and read the fitted coefficients.'),
  (11, 'module11_sliding_window', 'Slide the window', 3,
   'Compute a convolution by hand: for an output cell, take the matching 3 x 3 patch of the image, multiply each value by the window weight in the same position and add them up; then identify which output cells respond strongly to a dark-to-bright edge.'),
  (12, 'module12_bucket_memory', 'Run the bucket', 1,
   'Understand memory in sequence models with a leaky-bucket model of a watershed: predict the flow pattern, then step through storage, inflow (input gate), kept water (forget gate) and outflow one time step at a time, and see how memory delays the response to rain.'),
  (12, 'module12_attention', 'Compute attention by hand', 2,
   'Carry out attention by hand: turn relevance scores for earlier time steps into weights that add up to 1, compute the weighted average of the earlier values, and draw the weights.'),
  (13, 'module13_neighbors', 'Nearest neighbors', 1,
   'Compute distances between points described by two numbers, find a new point''s nearest neighbors, and label it by majority vote, as nearest-neighbor classification does with embeddings.'),
  (13, 'module13_change_detection', 'Map what changed', 2,
   'Detect change over time by computing how far each pixel''s embedding moved between two years, and mark on a map the pixels that moved more than a given cutoff.'),
  (14, 'module14_overfit_curve', 'Predict the test curve', 1,
   'Predict how error on new data changes as a model gets more complex, then compute the gap between test and training error at each complexity level and choose the level a careful modeler would use.'),
  (14, 'module14_spatial_blocks', 'Build an honest test set', 2,
   'Build a spatially honest test set so that no test point is close to a training point, then compare cross-validation scores from a random split and a block split and explain the difference.'),
  (15, 'module15_threshold', 'Choose a cutoff for the field crew', 1,
   'Choose a classification cutoff for a stated goal, then count true and false positives and negatives at that cutoff and compute accuracy, precision and recall from the counts.'),
  (15, 'module15_roc', 'Draw the ROC curve', 2,
   'Compute true and false positive counts and rates at several cutoffs, plot the resulting (false positive rate, true positive rate) points, and interpret the ROC curve and the area under it.')
) as v(module_number, exercise_key, title, order_index, learning_objective)
join modules m on m.module_number = v.module_number
on conflict (exercise_key) do nothing;
