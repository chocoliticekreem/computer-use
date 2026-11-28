import React from "react";
import { Composition, Still } from "remotion";
import { Banner } from "./Banner";
export const Root: React.FC = () => (
  <>
    <Still id="Banner" component={Banner} width={1600} height={900} />
  </>
);
